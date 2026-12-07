import XCTest
@testable import TheRecruitingCompass

/// ios#653 / web#1838: the account-level "Share usage analytics" setting.
@MainActor
final class AnalyticsOptOutTests: XCTestCase {
  nonisolated deinit {}
  private var harness: AnalyticsHarness!
  private var transport: RecordingTransport { harness.transport }

  override func setUp() {
    super.setUp()
    harness = AnalyticsHarness()
  }

  override func tearDown() {
    harness.restore()
    harness = nil
    super.tearDown()
  }

  private func makeUser(optOut: Bool?) -> User {
    User(
      id: "user-1", email: "pat@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player,
      analyticsOptOut: optOut
    )
  }

  func testIdentify_optedOutUser_optsOutResetsAndNeverIdentifies() {
    Analytics.identify(user: makeUser(optOut: true))

    XCTAssertEqual(transport.optOutCount, 1)
    XCTAssertEqual(transport.resetCount, 1)
    XCTAssertTrue(transport.identifies.isEmpty)
    XCTAssertTrue(transport.unsets.isEmpty)
    XCTAssertEqual(transport.order, ["optOut", "reset"])
  }

  func testCapture_afterOptOut_sendsNothing() {
    Analytics.identify(user: makeUser(optOut: true))

    Analytics.capture("school_added")
    Analytics.screen("Dashboard")

    XCTAssertTrue(transport.events.isEmpty)
    XCTAssertTrue(transport.screens.isEmpty)
  }

  func testIdentify_sharingUser_optsInAndIdentifiesWithRole() {
    Analytics.identify(user: makeUser(optOut: false))

    XCTAssertEqual(transport.optInCount, 1)
    XCTAssertEqual(transport.optOutCount, 0)
    XCTAssertEqual(transport.identifies.first?.userId, "user-1")
    XCTAssertEqual(transport.identifies.first?.properties["role"] as? String, "player")
  }

  func testIdentify_missingColumn_defaultsToSharing() {
    Analytics.identify(user: makeUser(optOut: nil))

    XCTAssertEqual(transport.optOutCount, 0)
    XCTAssertEqual(transport.identifies.count, 1)
  }

  func testOptingBackIn_resumesCapture() {
    Analytics.identify(user: makeUser(optOut: true))
    Analytics.applyConsent(optOut: false)

    Analytics.capture("school_added")
    Analytics.screen("Dashboard")

    XCTAssertEqual(transport.events(named: "school_added").count, 1)
    XCTAssertEqual(transport.screens.count, 1)
  }

  func testApplyConsent_optOut_isIdempotentlySafeAndKeepsErrorReportingUntouched() {
    Analytics.applyConsent(optOut: true)
    Analytics.applyConsent(optOut: true)

    XCTAssertEqual(transport.optOutCount, 2)
    XCTAssertTrue(transport.events.isEmpty)
  }

  func testAuthManagerLogin_optedOutAccount_neverIdentifies() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let user = makeUser(optOut: true)
    let session = Session(
      accessToken: "token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh", user: user
    )
    let supabase = MockSupabaseManager()
    supabase.signInResult = .success((user: user, session: session))
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())

    try await auth.login(email: "pat@example.com", password: "password123", captchaToken: "t")

    XCTAssertTrue(transport.identifies.isEmpty)
    XCTAssertEqual(transport.optOutCount, 1)
  }
}
