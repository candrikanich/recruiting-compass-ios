import XCTest
@testable import TheRecruitingCompass

/// ios#971: signup answers are asked for on behalf of one account, and a sign-in that fails leaves the one the
/// app shows as it was.
@MainActor
final class AuthManagerAccountBindingTests: XCTestCase {
  nonisolated deinit {}

  private var supabase: MockSupabaseManager!
  private var provisioning: MockAccountProvisioning!
  private var sut: AuthManager!

  private let user = User(
    id: "user-1", email: "a@example.com", emailConfirmedAt: nil,
    createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player
  )
  private var session: Session {
    Session(
      accessToken: "access", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh", user: user
    )
  }

  override func setUp() async throws {
    supabase = MockSupabaseManager()
    provisioning = MockAccountProvisioning()
    sut = AuthManager(supabaseManager: supabase, accountProvisioning: provisioning)
    while sut.isCheckingSession { try await Task.sleep(for: .milliseconds(10)) }
    try? KeychainHelper.shared.delete(forKey: "savedSession")
  }

  override func tearDown() async throws {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
  }

  func testPasswordSignIn_asksForThatAccountsAnswers() async throws {
    supabase.signInResult = .success((user: user, session: session))

    try await sut.login(email: "a@example.com", password: "pw", captchaToken: "t")

    XCTAssertEqual(provisioning.flushedUserIds, ["user-1"])
  }

  func testLinkSignIn_asksForThatAccountsAnswers() async throws {
    supabase.signInWithTokenHashResult = .success((user: user, session: session))

    try await sut.establishSession(fromTokenHash: "hash")

    XCTAssertEqual(provisioning.flushedUserIds, ["user-1"])
  }

  func testSignUp_asksForThatAccountsAnswers() async throws {
    supabase.signUpResult = .success((user: user, session: session))

    try await signUp()

    XCTAssertEqual(provisioning.flushedUserIds, ["user-1"])
  }

  func testRestore_asksForTheRestoredAccountsAnswers() async throws {
    try KeychainHelper.shared.save(session, forKey: "savedSession")
    supabase.currentSessionResult = session

    await sut.restoreSession()

    XCTAssertEqual(provisioning.flushedUserIds, ["user-1"])
  }

  func testOfflineRestore_asksForTheCachedAccountsAnswers() async throws {
    try KeychainHelper.shared.save(session, forKey: "savedSession")
    supabase.currentSessionError = URLError(.notConnectedToInternet)

    await sut.restoreSession()

    XCTAssertTrue(sut.isAuthenticated)
    XCTAssertEqual(provisioning.flushedUserIds, ["user-1"])
  }

  func testSignUp_thatFailsWhileAnAccountIsShown_leavesItInPlace() async throws {
    supabase.signInResult = .success((user: user, session: session))
    try await sut.login(email: "a@example.com", password: "pw", captchaToken: "t")
    supabase.signUpResult = .success((user: user, session: session))

    do {
      try await signUp(beforePublish: { throw URLError(.timedOut) })
      XCTFail("the sign-up was meant to fail")
    } catch {}

    XCTAssertTrue(sut.isAuthenticated)
    XCTAssertEqual(supabase.restoredRefreshTokens, ["refresh"])
  }

  func testClientTokens_areKeptAfterAFailedSignUp() async throws {
    supabase.signInResult = .success((user: user, session: session))
    try await sut.login(email: "a@example.com", password: "pw", captchaToken: "t")
    supabase.currentAuthUserIdResult = "user-1"
    supabase.signUpResult = .failure(URLError(.timedOut))

    try? await signUp()

    XCTAssertEqual(supabase.restoredRefreshTokens, [])
  }

  func testLinkSignIn_thatFails_leavesNothingToRestore() async throws {
    supabase.signInResult = .success((user: user, session: session))
    try await sut.login(email: "a@example.com", password: "pw", captchaToken: "t")

    try? await sut.establishSession(fromTokenHash: "hash")

    XCTAssertFalse(sut.isAuthenticated)
    XCTAssertNil(try? KeychainHelper.shared.load(Session.self, forKey: "savedSession"))
  }

  func testPasswordSignIn_thatCannotBeSaved_isNotLeftSignedIn() async throws {
    supabase.signInResult = .success((user: user, session: session))
    let failing = AuthManager(
      supabaseManager: supabase, accountProvisioning: provisioning,
      persistSession: { _ in throw URLError(.cannotWriteToFile) }
    )
    while failing.isCheckingSession { try await Task.sleep(for: .milliseconds(10)) }

    do {
      try await failing.login(email: "a@example.com", password: "pw", captchaToken: "t")
      XCTFail("the sign-in was meant to fail")
    } catch {}

    XCTAssertFalse(failing.isAuthenticated)
  }

  private func signUp(beforePublish: (() async throws -> Void)? = nil) async throws {
    try await sut.signup(
      email: "a@example.com", password: "password123", fullName: "Account A",
      role: .player, familyCode: nil, captchaToken: "t", beforePublish: beforePublish
    )
  }
}
