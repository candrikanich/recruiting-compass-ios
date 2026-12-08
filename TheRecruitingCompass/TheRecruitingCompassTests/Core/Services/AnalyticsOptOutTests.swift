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
    XCTAssertEqual(transport.order, ["reset", "optOut"])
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

  func testIdentify_unknownSetting_failsClosed() {
    Analytics.identify(user: makeUser(optOut: nil))

    assertFailedClosed()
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

  // MARK: - Every sign-in path honours the account setting

  private func makeSession(optOut: Bool?) -> Session {
    Session(
      accessToken: "token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh",
      user: makeUser(optOut: optOut)
    )
  }

  private func assertOptedOutAndSilent(file: StaticString = #filePath, line: UInt = #line) {
    Analytics.capture("school_added")
    XCTAssertTrue(transport.identifies.isEmpty, "opted-out account was identified", file: file, line: line)
    XCTAssertTrue(transport.events.isEmpty, "opted-out account captured an event", file: file, line: line)
    XCTAssertGreaterThanOrEqual(transport.optOutCount, 1, file: file, line: line)
  }

  func testRestoreSession_accountOptedOutOnWeb_isHonouredEvenWhenCacheSaysSharing() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.currentSessionResult = makeSession(optOut: true)
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await Task.yield()
    try KeychainHelper.shared.save(makeSession(optOut: false), forKey: "savedSession")

    await auth.restoreSession()

    assertOptedOutAndSilent()
  }

  func testRestoreSession_offlineFallback_reappliesCachedOptOut() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.currentSessionError = URLError(.notConnectedToInternet)
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await Task.yield()
    try KeychainHelper.shared.save(makeSession(optOut: true), forKey: "savedSession")

    await auth.restoreSession()

    XCTAssertTrue(auth.isAuthenticated)
    assertOptedOutAndSilent()
  }

  func testEstablishSession_optedOutAccount_neverIdentifies() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.signInWithTokenHashResult = .success((user: makeUser(optOut: true), session: makeSession(optOut: true)))
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())

    try await auth.establishSession(fromTokenHash: "hash")

    assertOptedOutAndSilent()
  }

  func testSignup_optedOutAccount_neverIdentifies() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.signUpResult = .success((user: makeUser(optOut: true), session: makeSession(optOut: true)))
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())

    try await auth.signup(
      email: "pat@example.com", password: "password123", fullName: "Pat Doe",
      role: .player, familyCode: nil, captchaToken: "t"
    )

    XCTAssertTrue(transport.identifies.isEmpty)
    XCTAssertGreaterThanOrEqual(transport.optOutCount, 1)
  }

  // MARK: - Fail closed: nil means the profile fetch failed, never "the user agreed"

  private func assertFailedClosed(file: StaticString = #filePath, line: UInt = #line) {
    Analytics.capture("school_added")
    Analytics.screen("Dashboard")
    XCTAssertTrue(transport.identifies.isEmpty, "unknown setting was identified", file: file, line: line)
    XCTAssertTrue(transport.unsets.isEmpty, file: file, line: line)
    XCTAssertTrue(transport.events.isEmpty, "unknown setting captured an event", file: file, line: line)
    XCTAssertTrue(transport.screens.isEmpty, "unknown setting captured a screen", file: file, line: line)
    XCTAssertEqual(transport.optInCount, 0, "unknown setting lifted the SDK opt-out", file: file, line: line)
    XCTAssertGreaterThanOrEqual(transport.optOutCount, 1, file: file, line: line)
  }

  private func cachedSession() throws -> Session {
    try KeychainHelper.shared.load(Session.self, forKey: "savedSession")
  }

  func testLogin_profileFetchFellBack_failsClosed() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.signInResult = .success((user: makeUser(optOut: nil), session: makeSession(optOut: nil)))
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())

    try await auth.login(email: "pat@example.com", password: "password123", captchaToken: "t")

    assertFailedClosed()
  }

  func testSignup_profileFetchFellBack_failsClosed() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.signUpResult = .success((user: makeUser(optOut: nil), session: makeSession(optOut: nil)))
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())

    try await auth.signup(
      email: "pat@example.com", password: "password123", fullName: "Pat Doe",
      role: .player, familyCode: nil, captchaToken: "t"
    )

    assertFailedClosed()
  }

  /// `signInWithTokenHash` builds its metadata-only stub (`?? User(...)`) with no setting, which is what
  /// `establishSession` receives here.
  func testEstablishSession_tokenHashStubWithoutSetting_failsClosed() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.signInWithTokenHashResult = .success((user: makeUser(optOut: nil), session: makeSession(optOut: nil)))
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())

    try await auth.establishSession(fromTokenHash: "hash")

    assertFailedClosed()
  }

  func testRestoreSession_fetchFellBackWithNoCachedSetting_failsClosed() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.currentSessionResult = makeSession(optOut: nil)
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await Task.yield()
    try KeychainHelper.shared.save(makeSession(optOut: nil), forKey: "savedSession")

    await auth.restoreSession()

    XCTAssertTrue(auth.isAuthenticated)
    assertFailedClosed()
  }

  func testRestoreSession_offlineWithCachedSettingUnknown_failsClosed() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.currentSessionError = URLError(.notConnectedToInternet)
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await Task.yield()
    try KeychainHelper.shared.save(makeSession(optOut: nil), forKey: "savedSession")

    await auth.restoreSession()

    XCTAssertTrue(auth.isAuthenticated)
    assertFailedClosed()
  }

  func testRestoreSession_fetchFellBack_keepsCachedOptOutInMemoryAndKeychain() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.currentSessionResult = makeSession(optOut: nil)
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await Task.yield()
    try KeychainHelper.shared.save(makeSession(optOut: true), forKey: "savedSession")

    await auth.restoreSession()

    XCTAssertEqual(auth.user?.analyticsOptOut, true, "cached opt-out was overwritten by the fallback user")
    XCTAssertEqual(try cachedSession().user.analyticsOptOut, true, "Keychain opt-out was overwritten")
    assertFailedClosed()
  }

  func testRestoreSession_fetchFellBack_keepsCachedSharingChoice() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.currentSessionResult = makeSession(optOut: nil)
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await Task.yield()
    try KeychainHelper.shared.save(makeSession(optOut: false), forKey: "savedSession")

    await auth.restoreSession()

    XCTAssertEqual(auth.user?.analyticsOptOut, false)
    XCTAssertEqual(try cachedSession().user.analyticsOptOut, false)
    XCTAssertEqual(transport.identifies.count, 1)
    XCTAssertEqual(transport.optOutCount, 0)
  }

  func testRestoreSession_cachedSettingBelongsToAnotherAccount_isNotBorrowed() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    defer { try? KeychainHelper.shared.delete(forKey: "savedSession") }
    let supabase = MockSupabaseManager()
    supabase.currentSessionResult = makeSession(optOut: nil)
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await Task.yield()
    let other = User(
      id: "someone-else", email: "o@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player, analyticsOptOut: false
    )
    let cachedForOther = Session(
      accessToken: "t", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r", user: other
    )
    try KeychainHelper.shared.save(cachedForOther, forKey: "savedSession")

    await auth.restoreSession()

    XCTAssertNil(auth.user?.analyticsOptOut)
    assertFailedClosed()
  }
}
