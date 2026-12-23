import XCTest
@testable import TheRecruitingCompass

/// ios#957: a session result applies only if the account it was requested for is still the signed-in one.
@MainActor
final class AuthManagerAccountChangeTests: AccountChangeTestCase {
  nonisolated deinit {}

  // MARK: - refreshSession()

  func testRefresh_answeredBeforeAccountClosed_isAppliedThenCleared() async throws {
    let auth = try await signedIn(Self.userA)
    backend.setName(Self.userA, "Renamed")

    let user = try await auth.refreshSession()
    XCTAssertEqual(user.fullName, "Renamed")
    try await auth.logout()

    XCTAssertNil(auth.user)
    XCTAssertNil(savedSession)
    XCTAssertNil(clientUserId)
  }

  func testRefresh_answeredAfterAccountClosed_isIgnored() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    try await auth.logout()

    let outcome = await finish(refresh)

    XCTAssertThrowsError(try outcome.get())
    XCTAssertNil(auth.user)
    XCTAssertNil(auth.session)
    XCTAssertNil(savedSession)
    let next = await launch()
    XCTAssertFalse(next.isAuthenticated)
    XCTAssertNil(clientUserId)
  }

  func testRefresh_answeredAfterAccountClosedWithoutTheServer_leavesNothingToRestore() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    backend.signOutFails = true
    try await auth.logout()

    _ = await finish(refresh)
    let next = await launch()

    XCTAssertFalse(next.isAuthenticated)
    XCTAssertNil(savedSession)
    XCTAssertNil(clientUserId)
  }

  func testRefresh_cancelledAfterAccountClosed_isIgnored() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    try await auth.logout()

    refresh.cancel()
    let outcome = await refresh.result

    XCTAssertThrowsError(try outcome.get())
    XCTAssertNil(auth.user)
    XCTAssertNil(savedSession)
  }

  func testRefresh_answeredAfterAnotherAccountSignedIn_isIgnored() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    try await auth.logout()
    try await login(auth, Self.userB)

    _ = await finish(refresh)

    XCTAssertEqual(auth.user?.id, Self.userB)
    XCTAssertEqual(auth.session?.user.id, Self.userB)
    XCTAssertEqual(savedSessionUserId, Self.userB)
    XCTAssertEqual(clientUserId, Self.userB)
  }

  func testRefresh_answeredAfterSameAccountSignedInAgain_isIgnored() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    try await auth.logout()
    backend.setName(Self.userA, "Renamed")
    try await login(auth, Self.userA)
    let newToken = auth.session?.refreshToken

    _ = await finish(refresh)

    XCTAssertEqual(auth.user?.fullName, "Renamed")
    XCTAssertEqual(savedSession?.refreshToken, newToken)
  }

  func testRefresh_answeredAfterTheSessionWasCleared_isIgnored() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    try KeychainHelper.shared.delete(forKey: "savedSession")
    await auth.restoreSession()

    let outcome = await finish(refresh)

    XCTAssertThrowsError(try outcome.get())
    XCTAssertNil(auth.user)
    XCTAssertNil(savedSession)
  }

  // MARK: - Each way of signing in supersedes an earlier request

  func testRefresh_overtakenByAPasswordSignIn_isIgnored() async throws {
    try await assertSupersededBy { auth, supabase, session in
      supabase.signInResult = .success((user: session.user, session: session))
      try await auth.login(email: "b@example.com", password: "pw", captchaToken: "t")
    }
  }

  func testRefresh_overtakenByALinkSignIn_isIgnored() async throws {
    try await assertSupersededBy { auth, supabase, session in
      supabase.signInWithTokenHashResult = .success((user: session.user, session: session))
      try await auth.establishSession(fromTokenHash: "hash")
    }
  }

  func testRefresh_overtakenByASignUp_isIgnored() async throws {
    try await assertSupersededBy { auth, supabase, session in
      supabase.signUpResult = .success((user: session.user, session: session))
      try await auth.signup(
        email: "b@example.com", password: "password123", fullName: "Account B",
        role: .player, familyCode: nil, captchaToken: "t"
      )
    }
  }

  func testRefresh_overtakenByAFailedLinkSignIn_isIgnored() async throws {
    let supabase = MockSupabaseManager()
    let auth = AuthManager(supabaseManager: supabase, accountProvisioning: MockAccountProvisioning())
    await finishedChecking(auth)
    supabase.currentSessionResult = session(for: Self.userA)
    let gate = AsyncGate()
    supabase.currentSessionGate = gate
    let refresh = Task { try await auth.refreshSession() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    try? await auth.establishSession(fromTokenHash: "hash")
    gate.open()
    let outcome = await refresh.result

    XCTAssertThrowsError(try outcome.get())
    XCTAssertNil(auth.user)
    XCTAssertNil(savedSession)
  }

  // MARK: - Putting the client's session back

  func testReplaceSession_leavesANewerClientSessionAlone() async throws {
    _ = try await manager.signIn(email: backend.email(Self.userB), password: "pw", captchaToken: "t")
    let token = clientRefreshToken

    await manager.replaceSession(holding: "refresh-older", with: nil)

    XCTAssertEqual(clientRefreshToken, token)
  }

  func testReplaceSession_keepsTheClientWhenItAlreadyHoldsTheCurrentSession() async throws {
    let (_, session) = try await manager.signIn(email: backend.email(Self.userA), password: "pw", captchaToken: "t")
    backend.failingTokenChecks = [Self.userA]

    await manager.replaceSession(holding: session.refreshToken, with: session)

    XCTAssertEqual(clientRefreshToken, session.refreshToken)
  }

  // MARK: - Restore at launch

  func testRestore_accountClosedDuringProfileRead_keepsNothing() async throws {
    let auth = await heldLaunch(.profileRow)
    try await auth.logout()

    await finishLaunch(auth, releasing: .profileRow)

    assertNothingKept(auth)
  }

  func testRestore_accountClosedDuringTokenCheck_keepsNothingInTheClientEither() async throws {
    let auth = await heldLaunch(.tokenCheck)
    try await auth.logout()

    await finishLaunch(auth, releasing: .tokenCheck)

    assertNothingKept(auth)
  }

  func testRestore_answeredAfterAnotherAccountSignedIn_leavesThatAccountInPlace() async throws {
    for endpoint in [FakeAccountBackend.Endpoint.profileRow, .tokenCheck] {
      let auth = await heldLaunch(endpoint)
      try await auth.logout()
      try await login(auth, Self.userB)
      let token = auth.session?.refreshToken

      await finishLaunch(auth, releasing: endpoint)

      XCTAssertEqual(auth.user?.id, Self.userB, "\(endpoint)")
      XCTAssertEqual(savedSession?.refreshToken, token, "\(endpoint)")
      XCTAssertEqual(clientUserId, Self.userB, "\(endpoint)")
      let next = await launch()
      XCTAssertEqual(next.user?.id, Self.userB, "the newer session was ended: \(endpoint)")
      try await next.logout()
    }
  }

  func testRestore_answeredAfterSameAccountSignedInAgain_keepsTheNewTokens() async throws {
    let auth = await heldLaunch(.tokenCheck)
    try await auth.logout()
    try await login(auth, Self.userA)
    let token = auth.session?.refreshToken

    await finishLaunch(auth, releasing: .tokenCheck)

    XCTAssertEqual(savedSession?.refreshToken, token)
    XCTAssertEqual(clientRefreshToken, token)
  }

  func testRestore_newerAccountCannotBePutBack_dropsTheOlderTokens() async throws {
    let auth = await heldLaunch(.tokenCheck)
    try await auth.logout()
    try await login(auth, Self.userB)
    backend.failingTokenChecks = [Self.userB]

    await finishLaunch(auth, releasing: .tokenCheck)

    XCTAssertNil(clientUserId)
    XCTAssertEqual(auth.user?.id, Self.userB)
    XCTAssertEqual(savedSessionUserId, Self.userB)
  }

  func testRestore_failingAfterAccountChanged_doesNotClearTheNewerSession() async throws {
    backend.metadataHasRole = false
    let auth = await heldLaunch(.profileRow, expired: true)
    try await auth.logout()
    try await login(auth, Self.userB)
    backend.failingRows = [Self.userA]

    await finishLaunch(auth, releasing: .profileRow)

    XCTAssertEqual(auth.user?.id, Self.userB)
    XCTAssertTrue(auth.isAuthenticated)
    XCTAssertEqual(savedSessionUserId, Self.userB)
  }

  func testRestore_accountClosedWhileFinishingSetup_keepsNothing() async throws {
    let provisioning = HeldProvisioning()
    _ = try await signedIn(Self.userA)
    provisioning.gate = AsyncGate()
    let auth = startLaunch(provisioning: provisioning)
    let entered = await provisioning.gate?.untilEntered()
    XCTAssertEqual(entered, true)
    try await auth.logout()

    provisioning.gate?.open()
    await finishedChecking(auth)

    assertNothingKept(auth)
  }

  func testRestore_accountClosedWhileFinishingAnOfflineSetup_keepsNothing() async throws {
    backend.metadataHasRole = false
    let provisioning = HeldProvisioning()
    _ = try await signedIn(Self.userA)
    backend.failingRows = [Self.userA]
    provisioning.gate = AsyncGate(timeout: .seconds(30))
    let auth = startLaunch(provisioning: provisioning)
    await waitUntil(timeout: 20) { provisioning.gate?.enteredCount == 1 }
    try await auth.logout()

    provisioning.gate?.open()
    await finishedChecking(auth)

    assertNothingKept(auth)
  }

  func testRestore_answeredWhileTheAccountIsStillClosing_keepsNothingInTheClient() async throws {
    let auth = try await signedIn(Self.userA)
    backend.hold(.tokenCheck)
    let restore = Task { await auth.restoreSession() }
    await waitForHeld(.tokenCheck)
    backend.hold(.signOut)
    let closing = Task { try await auth.logout() }
    await waitForHeld(.signOut)

    backend.release(.tokenCheck)
    await restore.value
    backend.release(.signOut)
    try await closing.value

    assertNothingKept(auth)
  }

  // MARK: - Unchanged behaviour

  func testUnchanged_launchRestoresTheAccountAndTheClient() async throws {
    _ = try await signedIn(Self.userA)

    let next = await launch()

    XCTAssertTrue(next.isAuthenticated)
    XCTAssertEqual(next.user?.id, Self.userA)
    XCTAssertEqual(clientUserId, Self.userA)
  }

  func testUnchanged_refreshThatRotatesTheTokenKeepsTheAccountSignedIn() async throws {
    backend.tokenLifetime = 5
    let auth = try await signedIn(Self.userA)
    let oldToken = auth.session?.refreshToken
    backend.tokenLifetime = 3600

    _ = try await auth.refreshSession()

    XCTAssertTrue(auth.isAuthenticated)
    XCTAssertNotEqual(auth.session?.refreshToken, oldToken)
    XCTAssertEqual(savedSession?.refreshToken, auth.session?.refreshToken)
  }

  func testUnchanged_overlappingRefreshesBothApply() async throws {
    let auth = try await signedIn(Self.userA)
    let first = await heldRefresh(auth)

    let second = try await auth.refreshSession()
    let firstUser = try await finish(first).get()

    XCTAssertEqual(second.id, Self.userA)
    XCTAssertEqual(firstUser.id, Self.userA)
    XCTAssertTrue(auth.isAuthenticated)
  }

  func testUnchanged_rejectedRequestIsRetriedAfterARefresh() async throws {
    let auth = try await signedIn(Self.userA)
    let service = RejectsOnceVerificationService()
    let banner = EmailVerificationBannerViewModel(emailVerificationService: service, authManager: auth)

    await banner.resend()

    XCTAssertEqual(service.calls, 2)
    XCTAssertEqual(banner.resendMessage, "Sent!")
    XCTAssertTrue(auth.isAuthenticated)
  }

  func testUnchanged_offlineLaunchKeepsTheCachedAccount() async throws {
    _ = try await signedIn(Self.userA)
    backend.offline = true

    let next = await launch()

    XCTAssertTrue(next.isAuthenticated)
    XCTAssertEqual(next.user?.id, Self.userA)
  }

  func testUnchanged_lockedLaunchUnlocksIntoTheAccount() async throws {
    let auth = try await signedIn(Self.userA)
    try auth.enableBiometrics()

    let next = await launch(biometrics: MockBiometricService())
    XCTAssertTrue(next.isLocked)
    try await next.authenticateWithBiometrics()

    XCTAssertFalse(next.isLocked)
    XCTAssertEqual(next.user?.id, Self.userA)
  }

  func testUnchanged_sameAccountCanCloseAndReturn() async throws {
    let auth = try await signedIn(Self.userA)
    try await auth.logout()
    try await login(auth, Self.userA)

    _ = try await auth.refreshSession()
    let next = await launch()

    XCTAssertTrue(next.isAuthenticated)
    XCTAssertEqual(next.user?.id, Self.userA)
  }

  func testUnchanged_verificationPollingPicksUpTheConfirmation() async throws {
    let auth = try await signedIn(Self.userA)
    backend.markVerified(Self.userA)
    let polling = EmailVerificationViewModel(
      authManager: auth, turnstileTokenProvider: MockTurnstileTokenProvider(),
      accountProvisioning: MockAccountProvisioning()
    )

    polling.onAppear()
    await waitUntil { polling.verificationState == .verified }
    polling.onDisappear()

    XCTAssertTrue(auth.isAuthenticated)
  }

  // MARK: - Helpers

  private func assertSupersededBy(
    _ signIn: (AuthManager, MockSupabaseManager, Session) async throws -> Void,
    file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let supabase = MockSupabaseManager()
    let auth = AuthManager(
      supabaseManager: supabase, accountProvisioning: MockAccountProvisioning(), persistSession: { _ in }
    )
    await finishedChecking(auth)
    supabase.currentSessionResult = session(for: Self.userA)
    let gate = AsyncGate()
    supabase.currentSessionGate = gate
    let refresh = Task { try await auth.refreshSession() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, file: file, line: line)

    try await signIn(auth, supabase, session(for: Self.userB))
    gate.open()
    let outcome = await refresh.result

    XCTAssertThrowsError(try outcome.get(), file: file, line: line)
    XCTAssertEqual(auth.user?.id, Self.userB, file: file, line: line)
  }

  private func session(for userId: String) -> Session {
    let user = User(
      id: userId, email: "x@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player
    )
    return Session(
      accessToken: "token-\(userId)", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh-\(userId)", user: user
    )
  }

  private func heldRefresh(_ auth: AuthManager) async -> Task<User, Error> {
    backend.hold(.profileRow)
    let refresh = Task { try await auth.refreshSession() }
    await waitForHeld(.profileRow)
    return refresh
  }

  private func finish(_ refresh: Task<User, Error>) async -> Result<User, Error> {
    backend.release(.profileRow)
    return await refresh.result
  }

  /// A launch stopped part way through restoring account A.
  private func heldLaunch(_ endpoint: FakeAccountBackend.Endpoint, expired: Bool = false) async -> AuthManager {
    do {
      _ = try await signedIn(Self.userA)
      if expired, let saved = savedSession {
        try KeychainHelper.shared.save(
          Session(
            accessToken: saved.accessToken, tokenType: saved.tokenType, expiresIn: saved.expiresIn,
            expiresAt: 0, refreshToken: saved.refreshToken, user: saved.user
          ), forKey: "savedSession")
      }
    } catch {
      XCTFail("setup failed: \(error)")
    }
    backend.hold(endpoint)
    let auth = startLaunch()
    await waitForHeld(endpoint)
    return auth
  }

  private func finishLaunch(_ auth: AuthManager, releasing endpoint: FakeAccountBackend.Endpoint) async {
    backend.release(endpoint)
    await finishedChecking(auth)
  }

  private func assertNothingKept(_ auth: AuthManager, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertFalse(auth.isAuthenticated, file: file, line: line)
    XCTAssertNil(auth.user, file: file, line: line)
    XCTAssertNil(auth.session, file: file, line: line)
    XCTAssertNil(savedSession, file: file, line: line)
    XCTAssertNil(clientUserId, file: file, line: line)
  }
}

@MainActor
private final class HeldProvisioning: AccountProvisioning, @unchecked Sendable {
  var gate: AsyncGate?
  nonisolated deinit {}

  func flushPendingOnboardingStep1() async {
    await gate?.wait()
  }
}

private final class RejectsOnceVerificationService: EmailVerificationManaging, @unchecked Sendable {
  private(set) var calls = 0

  func resend(accessToken: String) async throws {
    calls += 1
    if calls == 1 { throw EmailVerificationServiceError.server(401, message: nil) }
  }
}
