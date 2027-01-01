import XCTest
@testable import TheRecruitingCompass

/// ios#987: the message sheet works for the account that opened it and must not send another account's token.
@MainActor
final class QuickCommunicationTokenTests: XCTestCase {
  nonisolated deinit {}

  private var auth: MockAuthManager!

  override func setUp() {
    super.setUp()
    auth = MockAuthManager()
    signIn("account-a", token: "token-a")
  }

  override func tearDown() {
    auth = nil
    super.tearDown()
  }

  private func signIn(_ id: String, token: String) {
    let user = User(
      id: id, email: "\(id)@example.com", emailConfirmedAt: nil, fullName: "Test Athlete",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil)
    auth.user = user
    auth.session = Session(
      accessToken: token, tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh", user: user)
  }

  func testSameAccount_getsItsToken() async {
    let source = QuickCommunicationView.accessTokenSource(for: auth)

    let token = await source()

    XCTAssertEqual(token, "token-a")
  }

  func testAnotherAccountSignedInSinceTheSheetOpened_getsNoToken() async {
    let source = QuickCommunicationView.accessTokenSource(for: auth)
    signIn("account-b", token: "token-b")

    let token = await source()

    XCTAssertNil(token)
  }

  func testAnotherAccountSignedInDuringTheRenewal_getsNoToken() async {
    let source = QuickCommunicationView.accessTokenSource(for: auth)
    auth.onCurrentAccessToken = { [unowned self] in signIn("account-b", token: "token-b") }

    let token = await source()

    XCTAssertNil(token)
  }
}
