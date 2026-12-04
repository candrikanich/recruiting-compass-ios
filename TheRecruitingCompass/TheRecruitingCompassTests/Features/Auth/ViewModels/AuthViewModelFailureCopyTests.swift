import XCTest
@testable import TheRecruitingCompass

/// ios#731: what the Auth screens show for a failed action. `SupabaseManager` throws `AuthError.serverError` or
/// `.unknown` for most failures, so these run the real `AuthManager` over a mock client throwing those values.
@MainActor
final class AuthViewModelFailureCopyTests: XCTestCase {
  nonisolated deinit {}

  private static let retired = ["That didn't work on our end", "An error occurred", "Please try again."]

  private let thrownByProduction: [AuthError] = [
    .serverError("Failed to update password"),
    .unknown(URLError(.badServerResponse))
  ]

  private func assertNamesAction(
    _ message: String?, _ expected: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertEqual(message, expected, file: file, line: line)
    for phrase in Self.retired {
      XCTAssertFalse(message?.contains(phrase) ?? false, "still contains \"\(phrase)\"", file: file, line: line)
    }
  }

  private func makeAuthManager(_ mock: MockSupabaseManager) -> AuthManager {
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    return AuthManager(supabaseManager: mock, accountProvisioning: MockAccountProvisioning())
  }

  func test_login_namesSignIn() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.signInResult = .failure(error)
      let sut = LoginViewModel(
        authManager: makeAuthManager(mock), biometricService: MockBiometricService(),
        turnstileTokenProvider: MockTurnstileTokenProvider()
      )
      sut.email = "a@b.co"
      sut.password = "ValidPassword123"

      await sut.login()

      assertNamesAction(sut.errorMessage, "Couldn't sign you in. Check your connection and try again.")
    }
  }

  func test_login_rawTransportError_namesSignInAndHidesItsText() {
    let sut = LoginViewModel(authManager: MockAuthManager(), biometricService: MockBiometricService(),
                             turnstileTokenProvider: MockTurnstileTokenProvider())
    let raw = NSError(domain: "Raw", code: 500, userInfo: [NSLocalizedDescriptionKey: "HTTP 500 db.internal"])

    assertNamesAction(sut.mapError(raw), "Couldn't sign you in. Check your connection and try again.")
  }

  func test_login_rawErrorMatchingPattern_keepsClassifiedCopy() {
    let sut = LoginViewModel(authManager: MockAuthManager(), biometricService: MockBiometricService(),
                             turnstileTokenProvider: MockTurnstileTokenProvider())
    let raw = NSError(domain: "Raw", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid credentials"])

    XCTAssertEqual(sut.mapError(raw), "Invalid email or password")
  }

  func test_signup_namesCreateAccount() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.signUpResult = .failure(error)
      let sut = SignupViewModel(
        authManager: makeAuthManager(mock), guardianService: MockGuardianService(),
        turnstileTokenProvider: MockTurnstileTokenProvider()
      )
      sut.selectRole(.parent)
      sut.firstName = "John"
      sut.lastName = "Doe"
      sut.email = "john@example.com"
      sut.password = "StrongPass123"
      sut.confirmPassword = "StrongPass123"
      sut.termsAccepted = true

      await sut.signup()

      assertNamesAction(sut.errorMessage, "Couldn't create your account. Check your connection and try again.")
    }
  }

  func test_forgotPassword_namesSendingTheResetEmail() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.resetPasswordError = error
      let sut = ForgotPasswordViewModel(
        authManager: makeAuthManager(mock), turnstileTokenProvider: MockTurnstileTokenProvider()
      )
      sut.email = "a@b.co"

      await sut.sendResetLink()

      assertNamesAction(sut.errorMessage, "Couldn't send the reset email. Check your connection and try again.")
    }
  }

  func test_resetPassword_namesUpdatingThePassword() async {
    for error in thrownByProduction {
      let mock = MockSupabaseManager()
      mock.updatePasswordError = error
      let sut = ResetPasswordViewModel(authManager: makeAuthManager(mock))
      sut.newPassword = "StrongPass123"
      sut.confirmPassword = "StrongPass123"

      await sut.resetPassword()

      guard case .error(let message) = sut.state else { return XCTFail("expected .error, got \(sut.state)") }
      assertNamesAction(message, "Couldn't update your password. Check your connection and try again.")
    }
  }

  func test_resetPassword_specificAuthError_keepsItsOwnCopy() async {
    let mock = MockSupabaseManager()
    mock.updatePasswordError = AuthError.expiredResetToken
    let sut = ResetPasswordViewModel(authManager: makeAuthManager(mock))
    sut.newPassword = "StrongPass123"
    sut.confirmPassword = "StrongPass123"

    await sut.resetPassword()

    XCTAssertEqual(sut.state, .error(message: "This password reset link has expired."))
  }
}
