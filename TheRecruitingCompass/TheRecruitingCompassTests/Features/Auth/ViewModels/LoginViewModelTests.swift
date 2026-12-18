import XCTest
@testable import TheRecruitingCompass

@MainActor
final class LoginViewModelTests: XCTestCase {
  nonisolated deinit {}
  var sut: LoginViewModel!
  var mockAuthManager: MockAuthManager!
  var mockBiometricService: MockBiometricService!
  var mockTurnstileProvider: MockTurnstileTokenProvider!

  override func setUp() {
    super.setUp()
    clearUserDefaults()
    mockAuthManager = MockAuthManager()
    mockBiometricService = MockBiometricService()
    mockTurnstileProvider = MockTurnstileTokenProvider()
    sut = LoginViewModel(
      authManager: mockAuthManager,
      biometricService: mockBiometricService,
      turnstileTokenProvider: mockTurnstileProvider
    )
  }

  override func tearDown() {
    sut = nil
    mockAuthManager = nil
    mockBiometricService = nil
    mockTurnstileProvider = nil
    clearUserDefaults()
    super.tearDown()
  }

  private func clearUserDefaults() {
    UserDefaults.standard.removeObject(forKey: "cachedEmail")
    UserDefaults.standard.synchronize()
    try? KeychainHelper.shared.delete(forKey: "cachedEmail")
  }

  // MARK: - Initialization Tests

  func testLoginViewModelInitialState() {
    XCTAssertEqual(sut.email, "")
    XCTAssertEqual(sut.password, "")
    XCTAssertFalse(sut.rememberMe)
    XCTAssertFalse(sut.isLoading)
    XCTAssertFalse(sut.isValidating)
    XCTAssertNil(sut.errorMessage)
    XCTAssert(sut.fieldErrors.isEmpty)
    XCTAssertFalse(sut.showTimeoutBanner)
  }

  // MARK: - Stale Field Error (ios#575)

  func testEditingEmailToValidValueClearsErrorAndEnablesSignIn() {
    sut.email = "abc"
    sut.password = "ValidPassword123"
    sut.validateEmail()
    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertFalse(sut.isFormValid)

    sut.email = "user@example.com"

    XCTAssertNil(sut.fieldErrors[.email])
    XCTAssertTrue(sut.fieldErrors.isEmpty)
    XCTAssertTrue(sut.isFormValid)
    XCTAssertEqual(sut.email, "user@example.com")
  }

  func testEditingPasswordToValidValueClearsError() {
    sut.email = "user@example.com"
    sut.password = ""
    sut.validatePassword()
    XCTAssertNotNil(sut.fieldErrors[.password])

    sut.password = "ValidPassword123"

    XCTAssertTrue(sut.fieldErrors.isEmpty)
    XCTAssertTrue(sut.isFormValid)
  }

  func testPristineFieldShowsNoErrorWhileTyping() {
    sut.email = "a"
    sut.email = "ab"
    XCTAssertTrue(sut.fieldErrors.isEmpty)
  }

  func testPristinePasswordShowsNoErrorWhileTyping() {
    sut.password = "a"
    sut.password = "ab"
    XCTAssertTrue(sut.fieldErrors.isEmpty)
  }

  func testBlurringEmailValidatesEmailOnly() {
    sut.email = "abc"
    sut.password = ""
    sut.fieldDidLoseFocus("email")
    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertNil(sut.fieldErrors[.password])
  }

  func testBlurringPasswordValidatesPasswordOnly() {
    sut.email = "abc"
    sut.password = ""
    sut.fieldDidLoseFocus("password")
    XCTAssertNotNil(sut.fieldErrors[.password])
    XCTAssertNil(sut.fieldErrors[.email])
  }

  func testBlurWithNothingFocusedDoesNothing() {
    sut.email = "abc"
    sut.password = ""
    sut.fieldDidLoseFocus(nil)
    XCTAssertTrue(sut.fieldErrors.isEmpty)
  }

  func testEditingToStillInvalidValueKeepsError() {
    sut.email = "abc"
    sut.validateEmail()
    sut.email = "abcd"
    XCTAssertNotNil(sut.fieldErrors[.email])
  }

  // MARK: - Happy Path Tests

  func testLoginWithValidCredentials() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"

    await sut.login()

    XCTAssertEqual(mockAuthManager.loginCallCount, 1)
    XCTAssertNil(sut.errorMessage)
    XCTAssertTrue(mockAuthManager.isAuthenticated)
  }

  func testLoginFetchesAndForwardsCaptchaToken() async {
    let mockTurnstile = MockTurnstileTokenProvider()
    mockTurnstile.tokenToReturn = "captcha-abc-123"
    sut = LoginViewModel(authManager: mockAuthManager, turnstileTokenProvider: mockTurnstile)
    sut.email = "user@example.com"
    sut.password = "password123"

    await sut.login()

    XCTAssertEqual(mockTurnstile.getTokenCallCount, 1)
    XCTAssertEqual(mockAuthManager.capturedLoginCaptchaToken, "captcha-abc-123")
  }

  func testLoginSurfacesCaptchaFailure() async {
    let mockTurnstile = MockTurnstileTokenProvider()
    mockTurnstile.shouldThrowError = true
    sut = LoginViewModel(authManager: mockAuthManager, turnstileTokenProvider: mockTurnstile)
    sut.email = "user@example.com"
    sut.password = "password123"

    await sut.login()

    XCTAssertEqual(mockAuthManager.loginCallCount, 0)
    XCTAssertEqual(sut.errorMessage, "Couldn't verify you're human. Try the check again.")
  }

  func testValidateEmailOnBlurWithValidEmail() {
    sut.email = "user@example.com"
    sut.validateEmail()

    XCTAssertNil(sut.fieldErrors[.email])
  }

  func testValidateEmailOnBlurWithInvalidEmail() {
    sut.email = "invalid-email"
    sut.validateEmail()

    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertEqual(sut.fieldErrors[.email], "Enter a valid email address")
  }

  func testValidateEmailOnBlurWithEmptyEmail() {
    sut.email = ""
    sut.validateEmail()

    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertEqual(sut.fieldErrors[.email], "Email is required")
  }

  func testValidatePasswordOnBlurWithValidPassword() {
    sut.password = "ValidPassword123"
    sut.validatePassword()

    XCTAssertNil(sut.fieldErrors[.password])
  }

  func testValidatePasswordOnBlurWithShortPassword() {
    sut.password = "short"
    sut.validatePassword()

    XCTAssertNotNil(sut.fieldErrors[.password])
    XCTAssertEqual(sut.fieldErrors[.password], "Password must be at least 8 characters")
  }

  func testValidatePasswordOnBlurWithEmptyPassword() {
    sut.password = ""
    sut.validatePassword()

    XCTAssertNotNil(sut.fieldErrors[.password])
    XCTAssertEqual(sut.fieldErrors[.password], "Password is required")
  }

  func testSignInButtonDisabledWhenFormInvalid() {
    sut.email = ""
    sut.password = ""

    XCTAssertTrue(sut.isButtonDisabled)
  }

  func testSignInButtonEnabledWhenFormValid() {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    sut.validateEmail()
    sut.validatePassword()

    XCTAssertFalse(sut.isButtonDisabled)
  }

  func testSignInButtonDisabledDuringLoading() {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    sut.validateEmail()
    sut.validatePassword()
    sut.isLoading = true

    XCTAssertTrue(sut.isButtonDisabled)
  }

  func testRememberMeCanToggle() {
    XCTAssertFalse(sut.rememberMe)

    sut.rememberMe = true
    XCTAssertTrue(sut.rememberMe)

    sut.rememberMe = false
    XCTAssertFalse(sut.rememberMe)
  }

  func testIsFormValidWhenFieldsValid() {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    sut.validateEmail()
    sut.validatePassword()

    XCTAssertTrue(sut.isFormValid)
  }

  func testIsFormValidWhenEmailInvalid() {
    sut.email = "invalid"
    sut.password = "ValidPassword123"
    sut.validateEmail()
    sut.validatePassword()

    XCTAssertFalse(sut.isFormValid)
  }

  func testIsFormValidWhenPasswordInvalid() {
    sut.email = "user@example.com"
    sut.password = "short"
    sut.validateEmail()
    sut.validatePassword()

    XCTAssertFalse(sut.isFormValid)
  }

  // MARK: - Error Handling Tests

  func testInvalidCredentialsError() async {
    sut.email = "user@example.com"
    sut.password = "WrongPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .invalidCredentials

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.errorMessage, "Invalid email or password")
    XCTAssertFalse(mockAuthManager.isAuthenticated)
  }

  func testNetworkTimeoutError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .networkError("Connection timed out")

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.errorMessage, "Connection timed out")
  }

  func testNetworkError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .networkError("No internet connection")

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.errorMessage, "No internet connection")
    XCTAssertFalse(mockAuthManager.isAuthenticated)
  }

  func testTooManyAttemptsError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .tooManyAttempts(retryAfter: "in 15 minutes")

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertTrue(sut.errorMessage?.contains("Too many login attempts") ?? false)
  }

  func testServerError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .serverError("Internal server error")

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.errorMessage, "Couldn't sign you in. Check your connection and try again.")
  }

  func testUserNotFoundError() async {
    sut.email = "nonexistent@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .userNotFound

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.errorMessage, "Email not found. Please sign up first.")
  }

  func testEmailNotVerifiedError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .emailNotVerified

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertTrue(sut.errorMessage?.contains("verify your email") ?? false)
  }

  func testDismissError() {
    sut.errorMessage = "Test error"

    sut.dismissError()

    XCTAssertNil(sut.errorMessage)
  }

  func testLoginValidatesFieldsBeforeAttempt() async {
    sut.email = "invalid"
    sut.password = "short"

    await sut.login()

    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertNotNil(sut.fieldErrors[.password])
  }

  // MARK: - Edge Case Tests

  func testVeryLongEmailAddress() {
    let longEmail = String(repeating: "a", count: 200) + "@example.com"
    sut.email = longEmail
    sut.validateEmail()

    XCTAssertNotNil(sut.email)
    XCTAssertGreaterThan(sut.email.count, 200)
  }

  func testVeryLongPassword() {
    let longPassword = String(repeating: "P@ssw0rd", count: 50)
    sut.password = longPassword
    sut.validatePassword()

    XCTAssertNil(sut.fieldErrors[.password])
    XCTAssertGreaterThan(sut.password.count, 100)
  }

  func testRapidValidationCalls() {
    sut.email = "user@example.com"

    sut.validateEmail()
    sut.validateEmail()
    sut.validateEmail()

    XCTAssertNil(sut.fieldErrors[.email])
  }

  func testFieldErrorsIndependentValidation() {
    sut.email = "invalid-email"
    sut.validateEmail()

    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertNil(sut.fieldErrors[.password])
  }

  func testWhitespaceOnlyEmailIsInvalid() {
    sut.email = "   "
    sut.validateEmail()

    XCTAssertNotNil(sut.fieldErrors[.email])
  }

  func testWhitespaceEmailIsTrimmedBeforeValidation() {
    sut.email = "  user@example.com  "
    sut.validateEmail()

    XCTAssertNil(sut.fieldErrors[.email])
  }

  // MARK: - Performance Tests

  // MARK: - State Transition Tests

  func testFieldErrorsResetOnNewInput() {
    sut.email = "invalid"
    sut.validateEmail()
    XCTAssertNotNil(sut.fieldErrors[.email])

    sut.email = "user@example.com"
    sut.validateEmail()

    XCTAssertNil(sut.fieldErrors[.email])
  }

  func testErrorMessageClearedOnNewLogin() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    sut.errorMessage = "Previous error"

    await sut.login()

    XCTAssertNil(sut.errorMessage)
  }

  // MARK: - Timeout Banner Tests

  func testTimeoutBannerShowsWhenTimeoutReasonProvided() async {
    let viewModelWithTimeout = LoginViewModel(
      authManager: mockAuthManager,
      turnstileTokenProvider: mockTurnstileProvider,
      timeoutReason: "timeout"
    )
    XCTAssertTrue(viewModelWithTimeout.showTimeoutBanner)
  }

  func testTimeoutBannerHidesWhenOtherReasonProvided() async {
    let viewModelWithOtherReason = LoginViewModel(
      authManager: mockAuthManager,
      turnstileTokenProvider: mockTurnstileProvider,
      timeoutReason: "other"
    )
    XCTAssertFalse(viewModelWithOtherReason.showTimeoutBanner)
  }

  func testDismissTimeoutBanner() {
    sut.showTimeoutBanner = true
    sut.dismissTimeoutBanner()
    XCTAssertFalse(sut.showTimeoutBanner)
  }

  // MARK: - Remember Me Tests

  func testRememberMeCachesEmailWhenTrue() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    sut.rememberMe = true
    sut.validateEmail()
    sut.validatePassword()

    await sut.login()

    let cached = try? KeychainHelper.shared.load(String.self, forKey: "cachedEmail")
    XCTAssertEqual(cached, "user@example.com")
  }

  func testRememberMeClearsCacheWhenFalse() async {
    try? KeychainHelper.shared.save("old@example.com", forKey: "cachedEmail")
    sut.email = "new@example.com"
    sut.password = "ValidPassword123"
    sut.rememberMe = false
    sut.validateEmail()
    sut.validatePassword()

    await sut.login()

    let cached = try? KeychainHelper.shared.load(String.self, forKey: "cachedEmail")
    XCTAssertNil(cached)
  }

  func testLoadsCachedEmailOnInit() async {
    clearUserDefaults()
    try? KeychainHelper.shared.save("cached@example.com", forKey: "cachedEmail")

    let viewModelWithCache = LoginViewModel(authManager: mockAuthManager, turnstileTokenProvider: mockTurnstileProvider)

    XCTAssertEqual(viewModelWithCache.email, "cached@example.com")
    XCTAssertTrue(viewModelWithCache.rememberMe)
  }

  // MARK: - Error Mapping Tests (via public login API so we don't depend on mapError visibility)

  func testMapErrorHandlesAuthError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .invalidCredentials

    await sut.login()

    XCTAssertEqual(sut.errorMessage, "Invalid email or password")
  }

  func testMapErrorHandlesUserNotFound() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .userNotFound

    await sut.login()

    XCTAssertEqual(sut.errorMessage, "Email not found. Please sign up first.")
  }

  func testMapErrorHandlesEmailNotVerified() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .emailNotVerified

    await sut.login()

    XCTAssertEqual(sut.errorMessage, "Please verify your email. Check your inbox for a verification link.")
  }

  func testMapErrorHandlesTooManyAttempts() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .tooManyAttempts(retryAfter: nil)

    await sut.login()

    XCTAssertEqual(sut.errorMessage, "Too many login attempts. Wait a few minutes, then try again.")
  }

  func testMapErrorHandlesNetworkError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .networkError("Connection failed")

    await sut.login()

    XCTAssertEqual(sut.errorMessage, "Connection failed")
  }

  func testMapErrorHandlesServerError() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .serverError("Internal error")

    await sut.login()

    XCTAssertEqual(sut.errorMessage, "Couldn't sign you in. Check your connection and try again.")
  }

  // MARK: - Validation State Tests

  func testValidatingStateSetsDuringEmailValidation() {
    sut.email = "test@example.com"
    XCTAssertFalse(sut.isValidating)

    sut.validateEmail()

    XCTAssertFalse(sut.isValidating, "isValidating should be reset after validation")
  }

  func testValidatingStateSetsDuringPasswordValidation() {
    sut.password = "ValidPassword123"
    XCTAssertFalse(sut.isValidating)

    sut.validatePassword()

    XCTAssertFalse(sut.isValidating, "isValidating should be reset after validation")
  }

  // MARK: - Integration Tests

  func testCompleteLoginFlowWithValidCredentials() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"

    sut.validateEmail()
    sut.validatePassword()

    XCTAssertTrue(sut.isFormValid)
    XCTAssertFalse(sut.isButtonDisabled)

    await sut.login()

    XCTAssertNil(sut.errorMessage)
    XCTAssertTrue(mockAuthManager.isAuthenticated)
  }

  func testCompleteLoginFlowWithInvalidForm() async {
    sut.email = "invalid-email"
    sut.password = "short"

    sut.validateEmail()
    sut.validatePassword()

    XCTAssertFalse(sut.isFormValid)
    XCTAssertTrue(sut.isButtonDisabled)

    await sut.login()

    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertNotNil(sut.fieldErrors[.password])
  }

  func testCompleteLoginFlowWithAuthError() async {
    sut.email = "user@example.com"
    sut.password = "WrongPassword123"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .invalidCredentials

    sut.validateEmail()
    sut.validatePassword()

    XCTAssertTrue(sut.isFormValid)

    await sut.login()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertFalse(mockAuthManager.isAuthenticated)
  }

  func testMultipleFailedLoginAttempts() async {
    sut.email = "user@example.com"
    sut.password = "WrongPassword"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .invalidCredentials

    await sut.login()
    XCTAssertEqual(mockAuthManager.loginCallCount, 1)

    await sut.login()
    XCTAssertEqual(mockAuthManager.loginCallCount, 2)

    XCTAssertNotNil(sut.errorMessage)
  }

  func testClearErrorAndRetry() async {
    sut.email = "user@example.com"
    sut.password = "WrongPassword"
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .invalidCredentials

    await sut.login()
    XCTAssertNotNil(sut.errorMessage)

    sut.dismissError()
    XCTAssertNil(sut.errorMessage)

    mockAuthManager.shouldThrowLoginError = false
    await sut.login()

    XCTAssertNil(sut.errorMessage)
    XCTAssertTrue(mockAuthManager.isAuthenticated)
  }

  func testRememberMeWithSuccessfulLogin() async {
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"
    sut.rememberMe = true

    await sut.login()

    let cached = try? KeychainHelper.shared.load(String.self, forKey: "cachedEmail")
    XCTAssertEqual(cached, "user@example.com")
  }

  func testNoRememberMeWithSuccessfulLogin() async {
    try? KeychainHelper.shared.save("old@example.com", forKey: "cachedEmail")
    sut.email = "new@example.com"
    sut.password = "ValidPassword123"
    sut.rememberMe = false

    await sut.login()

    let cached = try? KeychainHelper.shared.load(String.self, forKey: "cachedEmail")
    XCTAssertNil(cached)
  }

  // MARK: - Biometric Opt-In Tests

  func testShouldShowBiometricOptInAfterSuccessfulLoginWhenCapable() async {
    mockBiometricService.canEvaluateResult = true
    mockAuthManager.biometricEnabled = false
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"

    await sut.login()

    XCTAssertTrue(mockAuthManager.pendingBiometricEnrollmentOffer)
  }

  func testShouldNotShowBiometricOptInWhenDeviceNotCapable() async {
    mockBiometricService.canEvaluateResult = false
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"

    await sut.login()

    XCTAssertFalse(mockAuthManager.pendingBiometricEnrollmentOffer)
  }

  func testShouldNotShowBiometricOptInWhenAlreadyEnabled() async {
    mockBiometricService.canEvaluateResult = true
    mockAuthManager.biometricEnabled = true
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"

    await sut.login()

    XCTAssertFalse(mockAuthManager.pendingBiometricEnrollmentOffer)
  }

  func testShouldNotShowBiometricOptInOnFailedLogin() async {
    mockBiometricService.canEvaluateResult = true
    mockAuthManager.shouldThrowLoginError = true
    mockAuthManager.mockErrorToThrow = .invalidCredentials
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"

    await sut.login()

    XCTAssertFalse(mockAuthManager.pendingBiometricEnrollmentOffer)
  }

  func testBiometricEnrollmentOfferNotSetWhenBiometricsUnavailable() async {
    mockBiometricService.canEvaluateResult = false
    mockAuthManager.biometricEnabled = false
    sut.email = "user@example.com"
    sut.password = "ValidPassword123"

    await sut.login()

    XCTAssertFalse(mockAuthManager.pendingBiometricEnrollmentOffer)
  }
}
