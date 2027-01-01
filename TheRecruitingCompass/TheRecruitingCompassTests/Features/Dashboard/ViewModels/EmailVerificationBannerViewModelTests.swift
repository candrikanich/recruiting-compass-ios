import XCTest
@testable import TheRecruitingCompass

/// ios#987: what the verify-email banner does while, and after, its token is renewed.
@MainActor
final class EmailVerificationBannerViewModelTests: XCTestCase {
  nonisolated deinit {}

  private var auth: MockAuthManager!
  private var service: BannerVerificationService!
  private var sut: EmailVerificationBannerViewModel!

  private static let signInAgain = "Please sign in again to resend."

  override func setUp() {
    super.setUp()
    auth = MockAuthManager()
    service = BannerVerificationService()
    let user = user("account-a")
    auth.user = user
    auth.mockUserToReturn = user
    auth.session = Session(
      accessToken: "token-a", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh", user: user)
    sut = EmailVerificationBannerViewModel(emailVerificationService: service, authManager: auth)
  }

  override func tearDown() {
    sut = nil
    service = nil
    auth = nil
    super.tearDown()
  }

  private func user(_ id: String) -> User {
    User(
      id: id, email: "\(id)@example.com", emailConfirmedAt: nil, fullName: "Test Athlete",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil)
  }

  /// Someone else signs in, and there's no token for the request that was waiting.
  private func switchAccount() {
    auth.user = user("account-b")
    auth.session = nil
  }

  /// The button is disabled by `isResending`, so it has to be set before the wait, not after.
  func testResendIsMarkedInFlightWhileTheTokenIsRenewed() async {
    let gate = AsyncGate(blockedEntries: 1)
    auth.accessTokenGate = gate
    let resend = Task { await sut.resend() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    XCTAssertTrue(sut.isResending)

    gate.open()
    await resend.value
    XCTAssertFalse(sut.isResending)
    XCTAssertEqual(service.callCount, 1)
  }

  func testNoTokenForTheSameAccount_asksToSignInAgain() async {
    auth.session = nil

    await sut.resend()

    XCTAssertEqual(sut.resendMessage, Self.signInAgain)
    XCTAssertTrue(sut.resendFailed)
  }

  func testAccountChangesDuringTheRenewal_saysNothing() async {
    auth.onCurrentAccessToken = { [unowned self] in switchAccount() }

    await sut.resend()

    XCTAssertNil(sut.resendMessage)
    XCTAssertFalse(sut.resendFailed)
    XCTAssertEqual(service.callCount, 0)
  }

  func testNoTokenForTheRetry_asksTheSameAccountToSignInAgain() async {
    service.rejectsFirstCall = true
    var reads = 0
    auth.onCurrentAccessToken = { [unowned self] in
      reads += 1
      if reads == 2 { auth.session = nil }
    }

    await sut.resend()

    XCTAssertEqual(reads, 2)
    XCTAssertEqual(sut.resendMessage, Self.signInAgain)
    XCTAssertTrue(sut.resendFailed)
  }

  func testAccountChangesDuringTheRetrysRenewal_saysNothing() async {
    service.rejectsFirstCall = true
    var reads = 0
    auth.onCurrentAccessToken = { [unowned self] in
      reads += 1
      if reads == 2 { switchAccount() }
    }

    await sut.resend()

    XCTAssertEqual(reads, 2)
    XCTAssertNil(sut.resendMessage)
    XCTAssertFalse(sut.resendFailed)
    XCTAssertEqual(service.callCount, 1)
  }
}

private final class BannerVerificationService: EmailVerificationManaging, @unchecked Sendable {
  var callCount = 0
  var rejectsFirstCall = false

  func resend(accessToken: String) async throws {
    callCount += 1
    if rejectsFirstCall, callCount == 1 { throw EmailVerificationServiceError.server(401, message: nil) }
  }
}
