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
    XCTAssertTrue(inbox.discard(item))
    XCTAssertEqual(inbox.items, [])
    XCTAssertEqual(store.items(), [])
  }

  func test_signOutReset_deletesSharedItems() throws {
    let inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
    try store.add(kind: .event, title: "Camp")
    inbox.reload()
    let suite = "SharedItemsInboxTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    UserScopedStateReset.run(
      familyManager: FamilyManager(familyService: MockFamilyService(), authManager: MockAuthManager()),
      nuxProgressManager: NuxProgressManager(service: MockNuxProgressService()),
      onboardingManager: OnboardingManager(),
      entitlementStore: EntitlementStore(service: MockEntitlementService()),
      recentSearches: RecentSearchesStore(defaults: defaults),
      sharedItems: inbox
    )

    XCTAssertEqual(inbox.items, [])
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [])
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

  func test_thisBuildHasNoShareExtensionYet_soTheRowIsHidden() {
    XCTAssertFalse(SharedItemsInbox.isExtensionInstalled(in: .main))
    XCTAssertFalse(AppDestination.SidebarSection.recruiting.destinations(flags: nil).contains(.sharedItems))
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
