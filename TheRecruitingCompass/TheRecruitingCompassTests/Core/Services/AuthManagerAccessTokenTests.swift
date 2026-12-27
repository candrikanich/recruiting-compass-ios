import Auth
import Supabase
import XCTest
@testable import TheRecruitingCompass

/// ios#987: a request made after an hour in the background must carry a renewed token, not the one saved at launch.
@MainActor
final class AuthManagerAccessTokenTests: AccountChangeTestCase {
  nonisolated deinit {}

  /// Signed in with a token that has already expired; the next one the server issues is good for an hour.
  private func signedInWithExpiredToken() async throws -> AuthManager {
    let auth = await launch()
    backend.tokenLifetime = -60
    try await login(auth, Self.userA)
    backend.tokenLifetime = 3600
    return auth
  }

  func testExpiredToken_isRenewed() async throws {
    let auth = try await signedInWithExpiredToken()
    let saved = try XCTUnwrap(auth.session?.accessToken)

    let token = await auth.currentAccessToken()

    XCTAssertNotNil(token)
    XCTAssertNotEqual(token, saved)
    XCTAssertEqual(token, manager.client.auth.currentSession?.accessToken)
  }

  func testValidToken_isReturnedAsIs() async throws {
    let auth = try await signedIn(Self.userA)

    let token = await auth.currentAccessToken()

    XCTAssertNotNil(token)
    XCTAssertEqual(token, auth.session?.accessToken)
  }

  func testRenewalFails_keepsTheAccountSignedInAndReturnsTheSavedToken() async throws {
    let auth = try await signedInWithExpiredToken()
    backend.tokenRefreshFails = true

    let token = await auth.currentAccessToken()

    XCTAssertEqual(token, auth.session?.accessToken)
    XCTAssertNotNil(token)
    XCTAssertTrue(auth.isAuthenticated)
    XCTAssertEqual(savedSessionUserId, Self.userA)
  }

  func testSignedOut_returnsNil() async throws {
    let auth = try await signedIn(Self.userA)
    try await auth.logout()

    let token = await auth.currentAccessToken()

    XCTAssertNil(token)
  }

  func testClientOnAnotherAccount_neverReturnsThatAccountsToken() async throws {
    let auth = try await signedIn(Self.userA)
    let saved = try XCTUnwrap(auth.session?.accessToken)
    _ = try await manager.signIn(email: backend.email(Self.userB), password: "pw", captchaToken: "t")
    XCTAssertEqual(clientUserId, Self.userB)

    let token = await auth.currentAccessToken()

    XCTAssertEqual(token, saved)
  }

  func testAccountChangesDuringRenewal_returnsNil() async throws {
    let auth = try await signedInWithExpiredToken()
    backend.tokenRefreshFails = true
    backend.hold(.tokenRefresh)
    let request = Task { await auth.currentAccessToken() }
    await waitForHeld(.tokenRefresh)

    try await login(auth, Self.userB)
    backend.release(.tokenRefresh)
    let token = await request.value

    XCTAssertEqual(auth.user?.id, Self.userB)
    XCTAssertNil(token)
  }
}
