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

    var body: some View {
      Color.clear.tracksSharedItemsOwner(
        userId: account.userId, isCheckingSession: account.isCheckingSession, inbox: inbox) { account.resets += 1 }
    }
  }

  private var directory: URL!
  private var store: SharedItemStore!
  private var inbox: SharedItemsInbox!
  private var window: UIWindow?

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
    window.rootViewController = UIHostingController(rootView: Root(account: account, inbox: inbox))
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

  /// Nothing can run the app root in a unit test, so this pins the one line that attaches the wiring above.
  func test_appRoot_tracksTheSignedInUser() throws {
    let app = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("TheRecruitingCompass/TheRecruitingCompassApp.swift")
    let code = SwiftSourceLexer.lex(try String(contentsOf: app, encoding: .utf8)).code
      .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    XCTAssertTrue(code.contains(
      ".tracksSharedItemsOwner( userId: authManager.user?.id, isCheckingSession: authManager.isCheckingSession, "
        + "reset: resetUserScopedState)"))
  }
}
