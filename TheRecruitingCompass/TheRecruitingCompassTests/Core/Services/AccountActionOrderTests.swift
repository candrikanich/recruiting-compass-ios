import XCTest
@testable import TheRecruitingCompass

/// ios#971: the latest sign-in or sign-out asked for decides which account is left, in every part of the app.
@MainActor
final class AccountActionOrderTests: AccountChangeTestCase {
  nonisolated deinit {}

  func testOverlappingSignIns_agreeOnTheLatest() async throws {
    let auth = await launch()
    backend.hold(.profileRow)
    let first = Task { try await self.login(auth, Self.userA) }
    await waitForHeld(.profileRow)
    let second = Task { try await self.login(auth, Self.userB) }
    await settle()

    backend.release(.profileRow)
    try await first.value
    try await second.value

    assertSignedIn(auth, as: Self.userB)
  }

  func testOverlappingSignOutThenSignIn_agreeOnTheLatest() async throws {
    let auth = try await signedIn(Self.userA)
    backend.hold(.signOut)
    let out = Task { try await auth.logout() }
    await waitForHeld(.signOut)
    let again = Task { try await auth.logout() }
    let next = Task { try await self.login(auth, Self.userB) }
    await settle()

    backend.release(.signOut)
    try await out.value
    try await again.value
    try await next.value

    assertSignedIn(auth, as: Self.userB)
  }

  func testOverlappingSignInThenSignOut_agreeOnTheLatest() async throws {
    let auth = await launch()
    backend.hold(.profileRow)
    let first = Task { try await self.login(auth, Self.userA) }
    await waitForHeld(.profileRow)
    let out = Task { try await auth.logout() }
    await settle()

    backend.release(.profileRow)
    try await first.value
    try await out.value

    assertSignedOut(auth)
  }

  func testRefusedSignIn_leavesEveryPartOnOneAccount() async throws {
    let auth = await launch()
    backend.hold(.profileRow)
    let first = Task { try await self.login(auth, Self.userA) }
    await waitForHeld(.profileRow)
    let second = Task { try await auth.login(email: "nobody@example.com", password: "pw", captchaToken: "t") }
    await settle()

    backend.release(.profileRow)
    try await first.value
    let outcome = await second.result

    XCTAssertThrowsError(try outcome.get())
    assertSignedIn(auth, as: Self.userA)
  }

  func testUnfinishedSignIn_leavesEveryPartOnOneAccount() async throws {
    let auth = try await signedIn(Self.userA)

    do {
      try await auth.login(
        email: backend.email(Self.userB), password: "pw", captchaToken: "t",
        beforePublish: { throw URLError(.timedOut) }
      )
      XCTFail("the sign-in was meant to fail")
    } catch {}

    assertSignedIn(auth, as: Self.userA)
  }

  func testSignOut_thatGetsNoAnswer_stillFinishes() async throws {
    let auth = await launch(signOutPatience: .milliseconds(200))
    try await login(auth, Self.userA)
    backend.hold(.signOut)

    let out = Task { try await auth.logout() }
    await waitUntil { !auth.isAuthenticated }

    assertSignedOut(auth)
    let next = Task { try await self.login(auth, Self.userB) }
    await waitUntil { auth.isAuthenticated }
    assertSignedIn(auth, as: Self.userB)
    backend.releaseAll()
    try await out.value
    try await next.value
  }

  func testSignOut_whenTheDeviceTokenRemovalGetsNoAnswer_stillFinishes() async throws {
    let push = MockPushNotificationManager()
    let auth = await launch(pushNotifications: push, signOutPatience: .milliseconds(200))
    try await login(auth, Self.userA)
    let gate = AsyncGate(timeout: .seconds(30))
    push.deleteGate = gate

    let out = Task { try await auth.logout() }
    await waitUntil { !auth.isAuthenticated }

    assertSignedOut(auth)
    gate.open()
    try await out.value
  }

  // MARK: - Helpers

  /// Lets a request that does not have to wait run to its end, so one that does is told apart from it.
  private func settle() async {
    try? await Task.sleep(for: .milliseconds(500))
  }

  private func assertSignedIn(_ auth: AuthManager, as userId: String, line: UInt = #line) {
    XCTAssertTrue(auth.isAuthenticated, line: line)
    XCTAssertEqual(auth.user?.id, userId, "app", line: line)
    XCTAssertEqual(auth.session?.user.id, userId, "session", line: line)
    XCTAssertEqual(savedSessionUserId, userId, "Keychain", line: line)
    XCTAssertEqual(clientUserId, userId, "client", line: line)
  }

  private func assertSignedOut(_ auth: AuthManager, line: UInt = #line) {
    XCTAssertFalse(auth.isAuthenticated, line: line)
    XCTAssertNil(auth.user, line: line)
    XCTAssertNil(auth.session, line: line)
    XCTAssertNil(savedSession, line: line)
    XCTAssertNil(clientUserId, line: line)
  }
}
