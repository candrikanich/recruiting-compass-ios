import Helpers
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class SharedItemsInboxTests: XCTestCase {
  private var directory: URL!
  private var store: SharedItemStore!

  nonisolated deinit {}

  override func setUp() async throws {
    directory = FileManager.default.temporaryDirectory.appending(path: "SharedItemsInboxTests-\(UUID().uuidString)")
    store = SharedItemStore(directory: directory)
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: directory)
  }

  private func flags(disabled: [String]) async -> FeatureFlagStore {
    let service = MockFeatureFlagService()
    service.disabledKeys = disabled
    let suite = "SharedItemsInboxTests-\(UUID().uuidString)"
    addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
    let flags = FeatureFlagStore(service: service, defaults: UserDefaults(suiteName: suite)!)
    await flags.refresh()
    return flags
  }

  func test_reload_picksUpItemsSharedWhileTheAppWasInTheBackground() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    XCTAssertEqual(inbox.items, [])
    let item = try store.add(kind: .event, title: "Camp")
    inbox.reload()
    XCTAssertEqual(inbox.items, [item])
  }

  func test_userChanged_dropsThePreviousUsersItems() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    try store.add(kind: .event, title: "Camp")
    inbox.reload()
    inbox.userChanged(to: "user-b")
    XCTAssertEqual(inbox.items, [])
  }

  func test_discard_removesTheItem() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    let item = try store.add(kind: .event, title: "Camp")
    inbox.reload()
    inbox.discard(item)
    XCTAssertNil(inbox.errorText)
    XCTAssertEqual(inbox.items, [])
    XCTAssertEqual(store.items(), [])
  }

  func test_choosingToSignOut_deletesSharedItems() async throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    try store.add(kind: .event, title: "Camp")
    inbox.reload()

    var itemsDuringSignOut = 0
    await inbox.signOut { itemsDuringSignOut = store.items().count }

    XCTAssertEqual(itemsDuringSignOut, 1)
    XCTAssertEqual(inbox.items, [])
    inbox.userChanged(to: "user-a")
    XCTAssertEqual(inbox.items, [])
  }

  /// An expired session or a failed Face ID check signs out without the button that warns.
  func test_signedOutByTheApp_hidesItemsUntilTheSamePersonSignsIn() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    let item = try store.add(kind: .event, title: "Camp")
    inbox.reload()

    signOutByTheApp(inbox, from: "user-a")
    XCTAssertEqual(inbox.items, [])
    XCTAssertThrowsError(try store.add(kind: .event, title: "Shared while signed out"))

    UserScopedStateReset.userChanged(from: nil, to: "user-a", sharedItems: inbox) { XCTFail("nothing to reset") }
    XCTAssertEqual(inbox.items, [item])
  }

  func test_signedOutByTheApp_thenSomeoneElseSignsIn_deletesItems() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    try store.add(kind: .event, title: "Camp")
    signOutByTheApp(inbox, from: "user-a")

    inbox.userChanged(to: "user-b")
    XCTAssertEqual(inbox.items, [])
    inbox.userChanged(to: "user-a")
    XCTAssertEqual(inbox.items, [])
  }

  /// What the app root runs when the user goes away, with the real reset.
  private func signOutByTheApp(_ inbox: SharedItemsInbox, from id: String) {
    let suite = "SharedItemsInboxTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    UserScopedStateReset.userChanged(from: id, to: nil, sharedItems: inbox) {
      UserScopedStateReset.run(
        familyManager: FamilyManager(familyService: MockFamilyService(), authManager: MockAuthManager()),
        nuxProgressManager: NuxProgressManager(service: MockNuxProgressService()),
        onboardingManager: OnboardingManager(),
        entitlementStore: EntitlementStore(service: MockEntitlementService()),
        recentSearches: RecentSearchesStore(defaults: defaults)
      )
    }
  }

  // MARK: Checking for an account deletion

  func test_checkAccountDeletion_nothingToDeleteOrCorrect_doesNotAskTheServer() async {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    await inbox.checkAccountDeletion { XCTFail("asked"); return nil }
  }

  func test_checkAccountDeletion_failure_keepsTheDate() async {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    inbox.accountDeletionChanged(to: .now, for: "user-a")
    await inbox.checkAccountDeletion { throw URLError(.notConnectedToInternet) }
    XCTAssertTrue(store.hasAccountDeletionDate)
  }

  func test_checkAccountDeletion_requestedInTheAppMeanwhile_keepsTheNewerDate() async throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    try store.add(kind: .event, title: "Camp")
    inbox.reload()
    await inbox.checkAccountDeletion {
      inbox.accountDeletionChanged(to: .now, for: "user-a")
      return nil
    }
    XCTAssertTrue(store.hasAccountDeletionDate)
  }

  func test_checkAccountDeletion_someoneElseSignsInMeanwhile_isCheckedToo() async throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    inbox.accountDeletionChanged(to: .now, for: "user-a")
    await inbox.checkAccountDeletion {
      inbox.userChanged(to: "user-b")
      try store.add(kind: .event, title: "Camp")
      inbox.reload()
      await inbox.checkAccountDeletion { .now }
      XCTAssertTrue(store.hasAccountDeletionDate)
      return nil
    }
    XCTAssertTrue(store.hasAccountDeletionDate, "the first person's answer isn't about the second")
  }

  // MARK: Account changes, as the app root reports them

  func test_switchingAccounts_resetsThenRecordsTheNewOwner() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    try store.add(kind: .event, title: "Camp")
    UserScopedStateReset.userChanged(from: "user-a", to: "user-b", sharedItems: inbox) {}
    XCTAssertEqual(store.ownerId, "user-b")
    XCTAssertEqual(inbox.items, [])
  }

  func test_signingOut_resetsAndLeavesNoOwner() {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    var resets = 0
    UserScopedStateReset.userChanged(from: "user-a", to: nil, sharedItems: inbox) { resets += 1 }
    XCTAssertEqual(resets, 1)
    XCTAssertNil(store.ownerId)
  }

  func test_signingIn_doesNotReset() {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    UserScopedStateReset.userChanged(from: nil, to: "user-a", sharedItems: inbox) { XCTFail("nothing to reset") }
    XCTAssertEqual(store.ownerId, "user-a")
  }

  func test_sameAccountInAnotherCase_doesNotDeleteItems() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "abc-1")
    let item = try store.add(kind: .event, title: "Camp")
    UserScopedStateReset.userChanged(from: "abc-1", to: "ABC-1", sharedItems: inbox) { XCTFail("same user") }
    XCTAssertEqual(inbox.items, [item])
  }

  /// Offline, the user is built from sign-in metadata instead of the `users` row, whose IDs are lowercase.
  func test_userBuiltFromMetadata_hasTheSameIDAsTheDatabaseRow() throws {
    let id = UUID()
    let user = try XCTUnwrap(SupabaseManager.shared.createUserFromMetadata(
      userId: id.uuidString, email: "player@example.com", metadata: ["role": .string("player")]))
    XCTAssertEqual(user.id, id.uuidString.lowercased())
  }

  func test_userWithoutAnyProfile_hasTheSameIDAsTheDatabaseRow() {
    let id = UUID()
    XCTAssertEqual(SupabaseManager.userWithoutProfile(id: id, email: "player@example.com").id, id.uuidString.lowercased())
  }

  // MARK: Where it shows

  func test_menuRow_onlyWhenTheExtensionShipsAndTheSwitchIsOn() async {
    let recruiting = AppDestination.SidebarSection.recruiting
    let on = await flags(disabled: [])
    let off = await flags(disabled: ["share_inbox"])
    XCTAssertTrue(recruiting.destinations(flags: on, sharesItems: true).contains(.sharedItems))
    XCTAssertFalse(recruiting.destinations(flags: off, sharesItems: true).contains(.sharedItems))
    XCTAssertFalse(recruiting.destinations(flags: on, sharesItems: false).contains(.sharedItems))
    XCTAssertTrue(recruiting.destinations(flags: off, sharesItems: false).contains(.inboundDrafts))
  }

  /// Every entry point hides when this is false, so a renamed or dropped extension would hide them all.
  func test_thisBuildContainsTheShareExtension() {
    XCTAssertTrue(SharedItemsInbox.isExtensionInstalled(in: .main))
    XCTAssertTrue(AppDestination.SidebarSection.recruiting.destinations(flags: nil).contains(.sharedItems))
  }

  func test_homeCard_onlyWhileItemsWait() async {
    let on = await flags(disabled: [])
    let off = await flags(disabled: ["share_inbox"])
    XCTAssertTrue(SharedItemsCard.isShown(count: 1, isShipped: true, flags: on))
    XCTAssertFalse(SharedItemsCard.isShown(count: 0, isShipped: true, flags: on))
    XCTAssertFalse(SharedItemsCard.isShown(count: 1, isShipped: true, flags: off))
    XCTAssertFalse(SharedItemsCard.isShown(count: 1, isShipped: false, flags: on))
  }

  // MARK: Copy

  func test_copy_countsItems() {
    XCTAssertEqual(SharedItemsCard.title(count: 1), "1 shared item to review")
    XCTAssertEqual(SharedItemsCard.title(count: 2), "2 shared items to review")
    XCTAssertEqual(SignOutWarning.title(count: 1), "1 shared item will be deleted")
    XCTAssertEqual(SignOutWarning.title(count: 2), "2 shared items will be deleted")
  }
}
