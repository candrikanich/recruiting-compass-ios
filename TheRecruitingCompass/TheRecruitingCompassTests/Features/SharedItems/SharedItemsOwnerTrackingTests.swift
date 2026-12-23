import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The app root's own wiring, run in a hosted view: whose items they are, and when the app rereads them.
@MainActor
final class SharedItemsOwnerTrackingTests: XCTestCase {
  @Observable
  final class Account {
    var userId: String?
    var isCheckingSession: Bool
    var resets = 0

    init(userId: String?, isCheckingSession: Bool = false) {
      self.userId = userId
      self.isCheckingSession = isCheckingSession
    }
  }

  private struct Root: View {
    let account: Account
    let inbox: SharedItemsInbox
    let service: MockProfileService

    var body: some View {
      Color.clear.tracksSharedItemsOwner(
        userId: account.userId, isCheckingSession: account.isCheckingSession, inbox: inbox,
        deletionRequestedAt: service.getDeletionStatus) { account.resets += 1 }
    }
  }

  private var directory: URL!
  private var store: SharedItemStore!
  private var inbox: SharedItemsInbox!
  private var window: UIWindow?
  private let service = MockProfileService()

  nonisolated deinit {}

  override func setUp() async throws {
    directory = FileManager.default.temporaryDirectory.appending(path: "SharedItemsOwnerTrackingTests-\(UUID().uuidString)")
    store = SharedItemStore(directory: directory)
    inbox = SharedItemsInbox(store: store, isShipped: true)
  }

  override func tearDown() async throws {
    window?.isHidden = true
    window = nil
    try? FileManager.default.removeItem(at: directory)
  }

  private func show(_ account: Account) {
    let window = UIWindow(frame: UIScreen.main.bounds)
    window.rootViewController = UIHostingController(rootView: Root(account: account, inbox: inbox, service: service))
    window.makeKeyAndVisible()
    window.layoutIfNeeded()
    self.window = window
  }

  private func waitUntil(_ what: String, line: UInt = #line, _ condition: () -> Bool) async throws {
    for _ in 0..<100 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTFail("Timed out: \(what)", line: line)
  }

  func test_anotherAccount_resetsAndNeverShowsThePreviousUsersItems() async throws {
    let account = Account(userId: "user-a")
    show(account)
    try await waitUntil("the first owner is recorded") { store.ownerId == "user-a" }
    try store.add(kind: .event, title: "Camp")
    inbox.reload()
    XCTAssertEqual(inbox.items.count, 1)

    account.userId = "user-b"

    try await waitUntil("the new owner is recorded") { store.ownerId == "user-b" }
    XCTAssertEqual(account.resets, 1)
    XCTAssertEqual(inbox.items, [])
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [])
  }

  func test_sessionThatFailsToRestore_leavesNoOwner() async throws {
    store.setOwner("user-a")
    let account = Account(userId: nil, isCheckingSession: true)
    show(account)
    try await Task.sleep(for: .milliseconds(200))
    XCTAssertEqual(store.ownerId, "user-a", "the check hasn't finished")

    account.isCheckingSession = false

    try await waitUntil("the old owner is cleared") { store.ownerId == nil }
    XCTAssertEqual(account.resets, 0)
  }

  func test_returningToTheForeground_showsWhatWasSharedMeanwhile() async throws {
    show(Account(userId: "user-a"))
    try await waitUntil("the owner is recorded") { store.ownerId == "user-a" }
    let item = try store.add(kind: .event, title: "Camp")
    XCTAssertEqual(inbox.items, [])

    NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)

    try await waitUntil("the new item is listed") { inbox.items == [item] }
  }

  // MARK: Deletion requested or canceled on the web

  private let month: TimeInterval = 30 * 24 * 60 * 60

  private func shareItem(as userId: String) throws -> SharedItem {
    store.setOwner(userId)
    return try store.add(kind: .event, title: "Camp")
  }

  func test_launch_learnsOfADeletionRequestedOnTheWeb() async throws {
    _ = try shareItem(as: "user-a")
    service.stubbedDeletionRequestedAt = .now.addingTimeInterval(-month - 86_400)
    let account = Account(userId: nil, isCheckingSession: true)
    show(account)

    // As a restored session does: both change together.
    account.userId = "user-a"
    account.isCheckingSession = false

    try await waitUntil("the date is recorded") { store.hasAccountDeletionDate }
    XCTAssertEqual(service.getDeletionStatusCallCount, 1)
    account.userId = nil
    try await waitUntil("signed out") { store.ownerId == nil }
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [])
  }

  /// The request was made here, canceled on the web, and the app is next opened without signal, which signs it out.
  func test_launch_learnsOfACancellationOnTheWeb() async throws {
    let item = try shareItem(as: "user-a")
    store.setAccountDeletionDate(.distantPast, for: "user-a")
    let account = Account(userId: "user-a")
    show(account)

    try await waitUntil("the date is cleared") { !store.hasAccountDeletionDate }
    account.userId = nil
    try await waitUntil("signed out") { store.ownerId == nil }
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [item])
  }

  func test_signingIn_checksForADeletion() async throws {
    let account = Account(userId: nil)
    show(account)
    try await Task.sleep(for: .milliseconds(100))
    store.setOwner("user-a")
    store.setAccountDeletionDate(.distantFuture, for: "user-a")
    store.setOwner(nil)

    account.userId = "user-a"

    try await waitUntil("the date is cleared") { service.getDeletionStatusCallCount == 1 && !store.hasAccountDeletionDate }
  }

  /// Waits for the launch check to finish first, or that check would record the date and hide a missing one here.
  func test_returningToTheForeground_checksForADeletionAgain() async throws {
    _ = try shareItem(as: "user-a")
    store.setAccountDeletionDate(.distantFuture, for: "user-a")
    show(Account(userId: "user-a"))
    try await waitUntil("the launch check finished") { !store.hasAccountDeletionDate }
    XCTAssertEqual(service.getDeletionStatusCallCount, 1)
    service.stubbedDeletionRequestedAt = .now

    NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: nil)

    try await waitUntil("the date is recorded") { store.hasAccountDeletionDate }
    XCTAssertEqual(service.getDeletionStatusCallCount, 2)
  }

  /// Nothing can run the app root in a unit test, so this pins the one line that attaches the wiring above.
  func test_appRoot_tracksTheSignedInUser() throws {
    let app = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("TheRecruitingCompass/TheRecruitingCompassApp.swift")
    let code = SwiftSourceLexer.lex(try String(contentsOf: app, encoding: .utf8)).code
      .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    XCTAssertTrue(code.contains(
      ".tracksSharedItemsOwner( userId: authManager.user?.id, isCheckingSession: authManager.isCheckingSession, "
        + "deletionRequestedAt: ProfileServiceImpl().getDeletionStatus, reset: resetUserScopedState)"))
  }
}
