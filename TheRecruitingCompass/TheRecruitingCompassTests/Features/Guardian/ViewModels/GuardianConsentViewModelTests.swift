import XCTest
@testable import TheRecruitingCompass

/// ios#878: the guardian consent box on the claim screen. Nothing happens until it is ticked, on any path.
@MainActor
final class GuardianConsentViewModelTests: XCTestCase {
  nonisolated deinit {}

  private static let missing = "Please tick the box to confirm Alex Player's account."

  private var service: MockGuardianService!
  private var auth: MockAuthManager!
  private var captcha: MockTurnstileTokenProvider!
  private var announcer: MockAccessibilityAnnouncer!
  private var sut: GuardianClaimViewModel!

  private let guardian = User(
    id: "g1", email: "guardian@example.com", emailConfirmedAt: nil, fullName: "Guardian",
    createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil)

  override func setUp() async throws {
    service = MockGuardianService()
    service.mockClaimDetails = GuardianClaimDetails(
      guardianEmail: "guardian@example.com", playerName: "Alex Player",
      playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")
    auth = MockAuthManager()
    captcha = MockTurnstileTokenProvider()
    announcer = MockAccessibilityAnnouncer()
    sut = GuardianClaimViewModel(
      token: "t", guardianService: service, authManager: auth,
      turnstileTokenProvider: captcha, announcer: announcer)
    await sut.load()
    sut.loginPassword = "Password123"
    sut.signupFirstName = "Pat"
    sut.signupLastName = "Guardian"
    sut.signupPassword = "Password123"
    sut.signupConfirmPassword = "Password123"
  }

  private func signIn() {
    auth.isAuthenticated = true
    auth.user = guardian
    auth.setMockSession(Session(
      accessToken: "a", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r", user: guardian))
  }

  private func assertNothingHappened(file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(captcha.getTokenCallCount, 0, "No captcha", file: file, line: line)
    XCTAssertEqual(auth.loginCallCount, 0, "No sign-in", file: file, line: line)
    XCTAssertEqual(auth.signupCallCount, 0, "No account", file: file, line: line)
    XCTAssertEqual(service.acceptClaimCallCount, 0, "No accept", file: file, line: line)
    XCTAssertEqual(sut.consentError, Self.missing, file: file, line: line)
    XCTAssertEqual(announcer.announcedMessages, [Self.missing], file: file, line: line)
    XCTAssertNotEqual(sut.state, .confirmed, file: file, line: line)
    XCTAssertFalse(sut.isConfirming, file: file, line: line)
  }

  func testBoxStartsUnticked() {
    XCTAssertFalse(sut.consentAccepted)
    XCTAssertNil(sut.consentError)
  }

  func testUntickedWhileSignedInDoesNothing() async {
    signIn()

    await sut.confirm()

    assertNothingHappened()
  }

  func testUntickedSignInDoesNothing() async {
    await sut.confirm()

    assertNothingHappened()
  }

  func testUntickedCreateAccountDoesNothing() async {
    await sut.createAccountAndConfirm()

    assertNothingHappened()
  }

  func testUntickedBoxIsReportedAlongsideAnotherFieldProblem() async {
    sut.signupConfirmPassword = "Different123"

    await sut.createAccountAndConfirm()

    XCTAssertEqual(sut.errorMessage, "Passwords don't match")
    XCTAssertEqual(sut.consentError, Self.missing)
    XCTAssertEqual(auth.signupCallCount, 0)
  }

  func testTickingClearsTheError() async {
    await sut.createAccountAndConfirm()

    sut.consentAccepted = true

    XCTAssertNil(sut.consentError)
  }

  func testSignedInSendsTheTickedBox() async {
    signIn()
    sut.consentAccepted = true

    await sut.confirm()

    XCTAssertEqual(service.capturedAcceptClaimConsents, [true])
    XCTAssertEqual(sut.state, .confirmed)
  }

  func testSignInSendsTheTickedBox() async {
    sut.consentAccepted = true

    await sut.confirm()

    XCTAssertEqual(auth.loginCallCount, 1)
    XCTAssertEqual(service.capturedAcceptClaimConsents, [true])
    XCTAssertEqual(sut.state, .confirmed)
  }

  func testCreateAccountFailureKeepsTheBoxTickedAndRetryWorks() async {
    sut.consentAccepted = true
    auth.shouldThrowSignupError = true

    await sut.createAccountAndConfirm()

    XCTAssertTrue(sut.consentAccepted)
    XCTAssertEqual(service.acceptClaimCallCount, 0)

    auth.shouldThrowSignupError = false
    auth.mockUserToReturn = guardian
    await sut.createAccountAndConfirm()

    XCTAssertEqual(service.capturedAcceptClaimConsents, [true])
    XCTAssertEqual(sut.state, .confirmed)
  }

  func testBoxStaysTickedWhenSignupSendsTheGuardianToSignIn() async {
    sut.consentAccepted = true
    auth.shouldThrowSignupError = true
    auth.mockErrorToThrow = .emailAlreadyRegistered

    await sut.createAccountAndConfirm()

    XCTAssertFalse(sut.isCreatingAccount)
    XCTAssertTrue(sut.consentAccepted)
    XCTAssertEqual(service.acceptClaimCallCount, 0)
  }

  func testUntickedDuringSignInNeverAccepts() async {
    sut.consentAccepted = true
    auth.onLogin = { [sut] in sut?.consentAccepted = false }

    await sut.confirm()

    XCTAssertEqual(auth.loginCallCount, 1)
    XCTAssertFalse(service.capturedAcceptClaimConsents.contains(true))
    XCTAssertEqual(service.acceptClaimCallCount, 0)
    XCTAssertEqual(sut.consentError, Self.missing)
    XCTAssertFalse(sut.isConfirming)
  }

  func testUntickedDuringSignUpNeverAccepts() async {
    sut.consentAccepted = true
    auth.onSignup = { [sut] in sut?.consentAccepted = false }

    await sut.createAccountAndConfirm()

    XCTAssertEqual(auth.signupCallCount, 1)
    XCTAssertEqual(service.acceptClaimCallCount, 0)
    XCTAssertEqual(sut.consentError, Self.missing)
    XCTAssertFalse(sut.isConfirming)
  }

  func testUntickedWhileTheAccessTokenRenewsNeverAccepts() async {
    signIn()
    sut.consentAccepted = true
    let gate = AsyncGate()
    auth.accessTokenGate = gate

    let confirmation = Task { await sut.confirm() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    sut.consentAccepted = false
    gate.open()
    await confirmation.value

    XCTAssertEqual(service.acceptClaimCallCount, 0)
  }

  func testSecondSubmitWhileConfirmingIsIgnored() async {
    signIn()
    sut.consentAccepted = true
    let gate = AsyncGate(blockedEntries: 1)
    auth.accessTokenGate = gate

    let confirmation = Task { await sut.confirm() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await sut.confirm()
    await sut.createAccountAndConfirm()
    gate.open()
    await confirmation.value

    XCTAssertEqual(service.acceptClaimCallCount, 1)
    XCTAssertEqual(auth.signupCallCount, 0)
  }

  func testFailureKeepsTheBoxTickedAnnouncesItAndRetryWorks() async {
    signIn()
    sut.consentAccepted = true
    service.shouldThrowAcceptClaimError = true
    service.mockErrorToThrow = GuardianServiceError.server(500, message: "Try again in a moment.")

    await sut.confirm()

    XCTAssertTrue(sut.consentAccepted)
    XCTAssertEqual(announcer.announcedMessages, ["Try again in a moment."])

    service.shouldThrowAcceptClaimError = false
    await sut.confirm()

    XCTAssertEqual(service.capturedAcceptClaimConsents, [true, true])
    XCTAssertEqual(sut.state, .confirmed)
  }
}
