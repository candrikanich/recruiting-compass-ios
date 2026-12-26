import XCTest
@testable import TheRecruitingCompass

/// ios#957: requests that start while the account is being closed.
@MainActor
final class AuthManagerClosingTests: AccountChangeTestCase {
  nonisolated deinit {}

  func testRefresh_startedWhileClosingAndAnsweredAfter_isIgnored() async throws {
    for step in ClosingStep.allCases {
      let closing = try await heldClosing(at: step)
      let refresh = await closing.startRefresh()
      try await closing.finishClosing()

      let outcome = await closing.answer(refresh)

      XCTAssertThrowsError(try outcome.get(), "\(step)")
      XCTAssertNil(closing.auth.user, "\(step)")
      XCTAssertNil(closing.auth.session, "\(step)")
      XCTAssertNil(savedSession, "\(step)")
    }
  }

  func testRestore_startedWhileClosingAndAnsweredAfter_isIgnored() async throws {
    for step in ClosingStep.allCases {
      let closing = try await heldClosing(at: step)
      let gate = AsyncGate()
      closing.supabase.currentSessionGate = gate
      let restore = Task { await closing.auth.restoreSession() }
      let entered = await gate.untilEntered()
      XCTAssertTrue(entered)
      try await closing.finishClosing()

      gate.open()
      await restore.value

      XCTAssertFalse(closing.auth.isAuthenticated, "\(step)")
      XCTAssertNil(closing.auth.user, "\(step)")
      XCTAssertNil(closing.auth.session, "\(step)")
      XCTAssertNil(savedSession, "\(step)")
    }
  }

  func testRefresh_startedBeforeClosingAndAnsweredDuring_isIgnored() async throws {
    for step in ClosingStep.allCases {
      var pending: (AsyncGate, Task<User, Error>)?
      let closing = try await heldClosing(at: step) { auth, supabase in
        pending = await Closing.startRefresh(auth, supabase)
      }

      let outcome = await closing.answer(try XCTUnwrap(pending))

      XCTAssertThrowsError(try outcome.get(), "\(step)")
      try await closing.finishClosing()
      XCTAssertNil(savedSession, "\(step)")
    }
  }

  func testRefresh_startedAndAnsweredWhileClosing_isClearedWithTheRest() async throws {
    for step in ClosingStep.allCases {
      let closing = try await heldClosing(at: step)
      let refresh = await closing.startRefresh()
      _ = await closing.answer(refresh)

      try await closing.finishClosing()

      XCTAssertNil(closing.auth.user, "\(step)")
      XCTAssertNil(closing.auth.session, "\(step)")
      XCTAssertNil(savedSession, "\(step)")
    }
  }

  func testRefresh_startedWhileClosingAndAnsweredAfterTheNextSignIn_isIgnored() async throws {
    for step in ClosingStep.allCases {
      for next in [Self.userA, Self.userB] {
        let closing = try await heldClosing(at: step)
        let refresh = await closing.startRefresh()
        try await closing.finishClosing()
        closing.supabase.signInResult = .success((user: session(for: next).user, session: session(for: next, "new")))
        try await closing.auth.login(email: "x@example.com", password: "pw", captchaToken: "t")

        let outcome = await closing.answer(refresh)

        XCTAssertThrowsError(try outcome.get(), "\(step) \(next)")
        XCTAssertEqual(closing.auth.session?.refreshToken, "new-\(next)", "\(step)")
        XCTAssertEqual(savedSession?.refreshToken, "new-\(next)", "\(step)")
        try await closing.auth.logout()
      }
    }
  }

  func testRefresh_againstTheClient_startedWhileTheDeviceTokenIsRemoved_leavesNothingToRestore() async throws {
    let push = MockPushNotificationManager()
    let auth = await launch(pushNotifications: push)
    try await login(auth, Self.userA)
    push.deleteGate = AsyncGate(timeout: .seconds(20))
    let closing = Task { try await auth.logout() }
    let entered = await push.deleteGate?.untilEntered()
    XCTAssertEqual(entered, true)
    let refresh = await heldRefresh(auth)
    push.deleteGate?.open()
    try await closing.value

    let outcome = await finish(refresh)
    let next = await launch()

    XCTAssertThrowsError(try outcome.get())
    XCTAssertFalse(next.isAuthenticated)
    XCTAssertNil(savedSession)
  }

  func testClosingTheAccount_dropsTheClientSessionEvenWhenTheRequestFails() async throws {
    for offline in [false, true] {
      let auth = try await signedIn(Self.userA)
      XCTAssertEqual(clientUserId, Self.userA)
      backend.signOutFails = !offline
      backend.offline = offline

      try await auth.logout()

      XCTAssertNil(clientUserId, "offline: \(offline)")
      backend.signOutFails = false
      backend.offline = false
    }
  }

  // MARK: - Helpers

  private enum ClosingStep: CaseIterable { case removingDeviceToken, signingOut }

  /// An account part way through being closed, with every request under the test's control.
  @MainActor
  private struct Closing {
    let auth: AuthManager
    let supabase: MockSupabaseManager
    let held: AsyncGate
    let close: Task<Void, Error>

    func startRefresh() async -> (AsyncGate, Task<User, Error>) {
      await Self.startRefresh(auth, supabase)
    }

    static func startRefresh(
      _ auth: AuthManager, _ supabase: MockSupabaseManager
    ) async -> (AsyncGate, Task<User, Error>) {
      let gate = AsyncGate()
      supabase.currentSessionGate = gate
      let refresh = Task { try await auth.refreshSession() }
      let entered = await gate.untilEntered()
      XCTAssertTrue(entered)
      return (gate, refresh)
    }

    func answer(_ refresh: (AsyncGate, Task<User, Error>)) async -> Result<User, Error> {
      refresh.0.open()
      return await refresh.1.result
    }

    func finishClosing() async throws {
      held.open()
      try await close.value
    }
  }

  private func heldClosing(
    at step: ClosingStep, first: (AuthManager, MockSupabaseManager) async -> Void = { _, _ in }
  ) async throws -> Closing {
    let supabase = MockSupabaseManager()
    let push = MockPushNotificationManager()
    let auth = AuthManager(
      supabaseManager: supabase, accountProvisioning: MockAccountProvisioning(), pushNotifications: push
    )
    await finishedChecking(auth)
    supabase.signInResult = .success((user: session(for: Self.userA).user, session: session(for: Self.userA)))
    try await auth.login(email: "a@example.com", password: "pw", captchaToken: "t")
    supabase.currentSessionResult = session(for: Self.userA)
    await first(auth, supabase)
    let held = AsyncGate(timeout: .seconds(20))
    switch step {
    case .removingDeviceToken: push.deleteGate = held
    case .signingOut: supabase.signOutGate = held
    }
    let close = Task { try await auth.logout() }
    let entered = await held.untilEntered()
    XCTAssertTrue(entered)
    return Closing(auth: auth, supabase: supabase, held: held, close: close)
  }
}
