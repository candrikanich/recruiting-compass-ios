import XCTest
@testable import TheRecruitingCompass

/// Every way a session ends must take the family's data off the Home Screen.
@MainActor
final class AuthManagerWidgetSnapshotTests: XCTestCase {
  nonisolated deinit {}
  private var directory: URL!
  private var store: WidgetSnapshotStore!
  private var supabase: MockSupabaseManager!
  private var sut: AuthManager!

  override func setUp() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    directory = FileManager.default.temporaryDirectory.appending(path: "widget-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    store = WidgetSnapshotStore(directory: directory, reloadWidgets: {})
    supabase = MockSupabaseManager()
    sut = AuthManager(
      supabaseManager: supabase, accountProvisioning: MockAccountProvisioning(), widgetSnapshots: store)
    while sut.isCheckingSession { await Task.yield() }
    store.save(.nextUp(.init(step: nil, then: "Email Coach", viewer: .player, updatedAt: .now)))
  }

  override func tearDown() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    try? FileManager.default.removeItem(at: directory)
  }

  private func saveSession(expiresIn: Int) throws {
    let user = User(
      id: "test-user-id", email: "user@example.com", emailConfirmedAt: nil, fullName: "Sam",
      createdAt: "2024-01-01T00:00:00Z", updatedAt: "2024-01-01T00:00:00Z", role: .player)
    let session = Session(
      accessToken: "token", tokenType: "bearer", expiresIn: expiresIn,
      expiresAt: Int(Date.now.timeIntervalSince1970) + expiresIn, refreshToken: "refresh", user: user)
    try KeychainHelper.shared.save(session, forKey: "savedSession")
  }

  func test_logout_clearsTheSnapshot() async throws {
    try await sut.logout()
    XCTAssertEqual(store.load(), .signedOut)
  }

  func test_launchWithNoSavedSession_clearsTheSnapshot() async {
    await sut.restoreSession()
    XCTAssertEqual(store.load(), .signedOut)
  }

  func test_launchWithAnExpiredSession_clearsTheSnapshot() async throws {
    try saveSession(expiresIn: -3600)
    supabase.currentSessionError = AuthError.networkError("offline")
    await sut.restoreSession()
    XCTAssertEqual(store.load(), .signedOut)
  }

  func test_launchAfterTheAccountWasDeleted_clearsTheSnapshot() async throws {
    try saveSession(expiresIn: 3600)
    supabase.currentSessionError = AuthError.sessionInvalid
    await sut.restoreSession()
    XCTAssertEqual(store.load(), .signedOut)
  }

  func test_offlineLaunchWithAValidSession_keepsTheSnapshot() async throws {
    try saveSession(expiresIn: 3600)
    supabase.currentSessionError = AuthError.networkError("offline")
    await sut.restoreSession()
    XCTAssertTrue(sut.isAuthenticated)
    XCTAssertNotEqual(store.load(), .signedOut)
  }
}
