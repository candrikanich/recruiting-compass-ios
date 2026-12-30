import XCTest
@testable import TheRecruitingCompass

@MainActor
final class GuardianClaimViewModelTests: XCTestCase {
  nonisolated deinit {}
  var sut: GuardianClaimViewModel!
  var mockGuardianService: MockGuardianService!
  var mockAuthManager: MockAuthManager!
  var mockTurnstile: MockTurnstileTokenProvider!

  override func setUp() {
    super.setUp()
    mockGuardianService = MockGuardianService()
    mockAuthManager = MockAuthManager()
    mockTurnstile = MockTurnstileTokenProvider()
    sut = GuardianClaimViewModel(
      token: "test-token", guardianService: mockGuardianService,
      authManager: mockAuthManager, turnstileTokenProvider: mockTurnstile)
  }

  override func tearDown() {
    sut = nil
    mockGuardianService = nil
    mockAuthManager = nil
    mockTurnstile = nil
    super.tearDown()
  }

  func testLoadResolvesClaimAndPrefillsLoginEmail() async {
    mockGuardianService.mockClaimDetails = GuardianClaimDetails(
      guardianEmail: "guardian@example.com", playerName: "Alex Player",
      playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")

    await sut.load()

    XCTAssertEqual(mockGuardianService.resolveClaimCallCount, 1)
    XCTAssertEqual(mockGuardianService.capturedResolveClaimToken, "test-token")
    XCTAssertEqual(sut.claimDetails?.playerName, "Alex Player")
    XCTAssertEqual(sut.loginEmail, "guardian@example.com")
  }

  func testLoadSurfacesServerErrorAsState() async {
    mockGuardianService.shouldThrowResolveClaimError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(410, message: "This link has expired")

    await sut.load()

    XCTAssertEqual(sut.state, .error("This link has expired"))
  }

  func testConfirmWhenAlreadyAuthenticatedSkipsLogin() async {
    mockGuardianService.mockClaimDetails = GuardianClaimDetails(
      guardianEmail: "guardian@example.com", playerName: "Alex Player",
      playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")
    await sut.load()
    mockAuthManager.isAuthenticated = true
    let guardianUser = User(id: "g1", email: "guardian@example.com", emailConfirmedAt: nil,
                             fullName: "Guardian", createdAt: "2026-01-01T00:00:00Z",
                             updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil)
    mockAuthManager.user = guardianUser
    mockAuthManager.setMockSession(Session(
      accessToken: "existing-token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh",
      user: guardianUser))

    sut.consentAccepted = true
    await sut.confirm()

    XCTAssertEqual(mockAuthManager.loginCallCount, 0)
    XCTAssertEqual(mockGuardianService.acceptClaimCallCount, 1)
    XCTAssertEqual(mockGuardianService.capturedAcceptClaimToken, "test-token")
    XCTAssertEqual(sut.state, .confirmed)
  }

  func testConfirmWhenNotAuthenticatedLogsInFirst() async {
    mockGuardianService.mockClaimDetails = GuardianClaimDetails(
      guardianEmail: "guardian@example.com", playerName: "Alex Player",
      playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")
    await sut.load()
    mockAuthManager.isAuthenticated = false
    // MockAuthManager.login() stamps user.email with the email passed in, so this also
    // exercises the post-login guardian-email match.
    sut.loginEmail = "guardian@example.com"
    sut.loginPassword = "Password123"

    sut.consentAccepted = true
    await sut.confirm()

    XCTAssertEqual(mockAuthManager.loginCallCount, 1)
    XCTAssertEqual(mockGuardianService.acceptClaimCallCount, 1)
    XCTAssertEqual(sut.state, .confirmed)
  }

  func testConfirmSurfacesAcceptError() async {
    mockGuardianService.mockClaimDetails = GuardianClaimDetails(
      guardianEmail: "guardian@example.com", playerName: "Alex Player",
      playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")
    await sut.load()
    mockAuthManager.isAuthenticated = true
    let guardianUser = User(id: "g1", email: "guardian@example.com", emailConfirmedAt: nil,
                             fullName: "Guardian", createdAt: "2026-01-01T00:00:00Z",
                             updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil)
    mockAuthManager.user = guardianUser
    mockAuthManager.setMockSession(Session(
      accessToken: "existing-token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh",
      user: guardianUser))
    mockGuardianService.shouldThrowAcceptClaimError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(403, message: "This link was sent to a different email.")

    sut.consentAccepted = true
    await sut.confirm()

    XCTAssertEqual(sut.errorMessage, "This link was sent to a different email.")
    XCTAssertNotEqual(sut.state, .confirmed)
  }

  /// A signed-in session that doesn't match the claim's guardian email must be blocked
  /// from accepting — regression test for the wrong-account confirmation bug.
  func testConfirmWithMismatchedSessionIsBlocked() async {
    mockGuardianService.mockClaimDetails = GuardianClaimDetails(
      guardianEmail: "guardian@example.com", playerName: "Alex Player",
      playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")
    await sut.load()
    mockAuthManager.isAuthenticated = true
    let playerUser = User(id: "p1", email: "player@example.com", emailConfirmedAt: nil,
                           fullName: "Alex Player", createdAt: "2026-01-01T00:00:00Z",
                           updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil)
    mockAuthManager.user = playerUser
    mockAuthManager.setMockSession(Session(
      accessToken: "player-token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh",
      user: playerUser))

    sut.consentAccepted = true
    await sut.confirm()

    XCTAssertFalse(sut.isAuthenticatedAsGuardian)
    XCTAssertEqual(mockGuardianService.acceptClaimCallCount, 0)
    XCTAssertNotEqual(sut.state, .confirmed)
  }

  // MARK: - Create account from the claim link (ios#456)

  private func loadClaimAndFillSignup() async {
    mockGuardianService.mockClaimDetails = GuardianClaimDetails(
      guardianEmail: "guardian@example.com", playerName: "Alex Player",
      playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")
    await sut.load()
    mockAuthManager.isAuthenticated = false
    sut.signupFirstName = "Pat"
    sut.signupLastName = "Guardian"
    sut.signupPassword = "Password123"
    sut.signupConfirmPassword = "Password123"
    sut.consentAccepted = true
  }

  /// A guardian who signs up without `skipVerificationEmail` gets a solo family from the server
  /// (`family_intent = 'create'`), and accepting the claim then adds them to the player's family as well:
  /// two families. The claim sign-up must join, like web's claim page.
  func testCreateAccountSignsUpAsParentJoiningTheExistingFamily() async {
    await loadClaimAndFillSignup()

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertEqual(mockAuthManager.capturedSignupSkipVerificationEmail, true)
    XCTAssertEqual(mockAuthManager.capturedSignupRole, .parent)
    XCTAssertEqual(mockAuthManager.capturedSignupEmail, "guardian@example.com")
    XCTAssertNil(mockAuthManager.capturedSignupFamilyCode)
    XCTAssertEqual(mockAuthManager.capturedSignupFullName, "Pat Guardian")
  }

  func testCreateAccountAcceptsTheClaimAfterSignup() async {
    await loadClaimAndFillSignup()

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockGuardianService.acceptClaimCallCount, 1)
    XCTAssertEqual(mockGuardianService.capturedAcceptClaimToken, "test-token")
    XCTAssertEqual(sut.state, .confirmed)
  }

  func testCreateAccountWithMismatchedPasswordsDoesNotSignUp() async {
    await loadClaimAndFillSignup()
    sut.signupConfirmPassword = "Different123"

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
    XCTAssertEqual(sut.errorMessage, "Passwords don't match")
  }

  func testCreateAccountWithoutAgreeingToTermsDoesNotSignUp() async {
    await loadClaimAndFillSignup()
    sut.consentAccepted = false

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(sut.consentError, "Please tick the box to confirm Alex Player's account.")
  }

  func testCreateAccountWithBlankNameDoesNotSignUp() async {
    await loadClaimAndFillSignup()
    sut.signupLastName = "  "

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
    XCTAssertEqual(sut.errorMessage, "Please enter your first and last name")
  }

  func testCreateAccountWithShortPasswordDoesNotSignUp() async {
    await loadClaimAndFillSignup()
    sut.signupPassword = "short"
    sut.signupConfirmPassword = "short"

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
    XCTAssertEqual(sut.errorMessage, "Password must be at least 8 characters")
  }

  func testCreateAccountSignupFailureShowsErrorAndNeverAccepts() async {
    await loadClaimAndFillSignup()
    mockAuthManager.shouldThrowSignupError = true

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockGuardianService.acceptClaimCallCount, 0)
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertNotEqual(sut.state, .confirmed)
  }

  /// The account exists once signup returns. If accepting then fails, the guardian stays signed in so the
  /// Confirm button can retry, instead of re-signing up into a duplicate-account error.
  func testCreateAccountAcceptFailureKeepsGuardianSignedInForRetry() async {
    await loadClaimAndFillSignup()
    mockGuardianService.shouldThrowAcceptClaimError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(500, message: "Try again in a moment.")

    await sut.createAccountAndConfirm()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.isAuthenticatedAsGuardian)
    XCTAssertEqual(sut.errorMessage, "Try again in a moment.")
    XCTAssertNotEqual(sut.state, .confirmed)
  }

  // MARK: - Existing account (create is the default, so this is a likely path)

  func testCreateAccountForTakenEmailPointsToSignInAndSwitchesForm() async {
    await loadClaimAndFillSignup()
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .emailAlreadyRegistered

    await sut.createAccountAndConfirm()

    XCTAssertEqual(sut.errorMessage, "Couldn't create an account with this email. If you already have one, sign in below.")
    XCTAssertFalse(sut.isCreatingAccount)
    XCTAssertEqual(sut.loginEmail, "guardian@example.com")
    XCTAssertEqual(mockGuardianService.acceptClaimCallCount, 0)
  }

  /// The server answers a duplicate email with the same generic failure as any other creation error.
  func testCreateAccountGenericServerFailurePointsToSignIn() async {
    await loadClaimAndFillSignup()
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .serverError("Unable to create account. Please try again.")

    await sut.createAccountAndConfirm()

    XCTAssertEqual(sut.errorMessage, "Couldn't create an account with this email. If you already have one, sign in below.")
    XCTAssertFalse(sut.isCreatingAccount)
  }

  func testCreateAccountNetworkFailureStaysOnCreateForm() async {
    await loadClaimAndFillSignup()
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .networkError("Could not reach the server. Check your connection and try again.")

    await sut.createAccountAndConfirm()

    XCTAssertTrue(sut.isCreatingAccount)
    XCTAssertEqual(sut.errorMessage, "Could not reach the server. Check your connection and try again.")
  }
}
