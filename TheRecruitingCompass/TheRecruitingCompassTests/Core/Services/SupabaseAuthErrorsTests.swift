import Auth
import XCTest
@testable import TheRecruitingCompass

/// #406: a wrong password reached Supabase but showed "An error occurred. Please try again." because the
/// raw SDK error ("Invalid login credentials") never became the app's `.invalidCredentials`.
final class SupabaseAuthErrorsTests: XCTestCase {

  private func apiError(_ message: String, code: Auth.ErrorCode, status: Int = 400) -> Auth.AuthError {
    .api(
      message: message,
      errorCode: code,
      underlyingData: Data(),
      underlyingResponse: HTTPURLResponse(
        url: URL(string: "https://example.supabase.co/auth/v1/token")!,
        statusCode: status, httpVersion: nil, headerFields: nil
      )!
    )
  }

  func test_signInError_wrongPassword_mapsToInvalidCredentials() {
    let error = apiError("Invalid login credentials", code: .invalidCredentials)

    let mapped = SupabaseAuthErrors.signInError(for: error)

    XCTAssertEqual(mapped?.errorDescription, TheRecruitingCompass.AuthError.invalidCredentials.errorDescription)
  }

  func test_signInError_unconfirmedEmail_mapsToEmailNotVerified() {
    let error = apiError("Email not confirmed", code: .emailNotConfirmed)

    let mapped = SupabaseAuthErrors.signInError(for: error)

    XCTAssertEqual(mapped?.errorDescription, TheRecruitingCompass.AuthError.emailNotVerified.errorDescription)
  }

  func test_signInError_rateLimited_mapsToTooManyAttempts() {
    let error = apiError("Request rate limit reached", code: .overRequestRateLimit, status: 429)

    let mapped = SupabaseAuthErrors.signInError(for: error)

    XCTAssertEqual(
      mapped?.errorDescription,
      TheRecruitingCompass.AuthError.tooManyAttempts(retryAfter: nil).errorDescription
    )
  }

  func test_signInError_captchaRejected_mapsToCaptchaFailed() {
    let error = apiError("captcha protection: request disallowed", code: .captchaFailed)

    let mapped = SupabaseAuthErrors.signInError(for: error)

    XCTAssertEqual(mapped?.errorDescription, TheRecruitingCompass.AuthError.captchaFailed.errorDescription)
  }

  func test_signInError_untypedInvalidLoginMessage_mapsToInvalidCredentials() {
    let error = NSError(domain: "wrapped", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid login credentials"])

    let mapped = SupabaseAuthErrors.signInError(for: error)

    XCTAssertEqual(mapped?.errorDescription, TheRecruitingCompass.AuthError.invalidCredentials.errorDescription)
  }

  func test_signInError_unrelatedError_isLeftForCallerToHandle() {
    let error = apiError("Database error querying schema", code: .unexpectedFailure, status: 500)

    XCTAssertNil(SupabaseAuthErrors.signInError(for: error))
  }
}

/// #778: leaked-password protection makes `auth.update` fail with `weak_password`; the reset screen showed a
/// generic error. Copy must match web `utils/weakPassword.ts` word for word.
final class SupabaseAuthErrorsUpdatePasswordTests: XCTestCase {

  private let rawSupabaseText = "Password is known to be weak and easy to guess, please choose a different one."

  private func apiError(code: Auth.ErrorCode) -> Auth.AuthError {
    .api(
      message: "raw supabase text",
      errorCode: code,
      underlyingData: Data(),
      underlyingResponse: HTTPURLResponse(
        url: URL(string: "https://example.supabase.co/auth/v1/user")!,
        statusCode: 400, httpVersion: nil, headerFields: nil
      )!
    )
  }

  func test_updatePasswordError_pwned_showsBreachCopy() {
    let error = Auth.AuthError.weakPassword(message: rawSupabaseText, reasons: ["pwned"])

    let mapped = SupabaseAuthErrors.updatePasswordError(for: error)

    XCTAssertEqual(
      mapped.errorDescription,
      "This password has shown up in a data breach. Choose a different one."
    )
  }

  func test_updatePasswordError_pwnedAmongOtherReasons_showsBreachCopy() {
    let error = Auth.AuthError.weakPassword(message: rawSupabaseText, reasons: ["length", "pwned"])

    XCTAssertEqual(
      SupabaseAuthErrors.updatePasswordError(for: error).errorDescription,
      "This password has shown up in a data breach. Choose a different one."
    )
  }

  func test_updatePasswordError_weakWithoutPwned_showsTooEasyCopy() {
    let error = Auth.AuthError.weakPassword(message: rawSupabaseText, reasons: ["length", "characters"])

    XCTAssertEqual(
      SupabaseAuthErrors.updatePasswordError(for: error).errorDescription,
      "This password is too easy to guess. Choose a different one."
    )
  }

  func test_updatePasswordError_weakWithNoReasons_showsTooEasyCopy() {
    let error = Auth.AuthError.weakPassword(message: rawSupabaseText, reasons: [])

    XCTAssertEqual(
      SupabaseAuthErrors.updatePasswordError(for: error).errorDescription,
      "This password is too easy to guess. Choose a different one."
    )
  }

  func test_updatePasswordError_weakPasswordApiCode_showsTooEasyCopy() {
    let mapped = SupabaseAuthErrors.updatePasswordError(for: apiError(code: .weakPassword))

    XCTAssertEqual(mapped.errorDescription, "This password is too easy to guess. Choose a different one.")
  }

  func test_updatePasswordError_neverShowsRawSupabaseText() {
    let error = Auth.AuthError.weakPassword(message: rawSupabaseText, reasons: ["pwned"])

    let shown = SupabaseAuthErrors.updatePasswordError(for: error).errorDescription ?? ""

    XCTAssertFalse(shown.contains("known to be weak"))
  }

  func test_updatePasswordError_invalidToken_unchanged() {
    let mapped = SupabaseAuthErrors.updatePasswordError(for: apiError(code: .badJWT))

    XCTAssertEqual(mapped.errorDescription, TheRecruitingCompass.AuthError.invalidResetToken.errorDescription)
  }

  func test_updatePasswordError_expiredToken_unchanged() {
    let mapped = SupabaseAuthErrors.updatePasswordError(for: apiError(code: .otpExpired))

    XCTAssertEqual(mapped.errorDescription, TheRecruitingCompass.AuthError.expiredResetToken.errorDescription)
  }

  func test_updatePasswordError_otherError_staysGenericServerError() {
    let mapped = SupabaseAuthErrors.updatePasswordError(for: apiError(code: .overRequestRateLimit))

    guard case .serverError("Failed to update password") = mapped else {
      return XCTFail("expected generic serverError, got \(mapped)")
    }
  }
}

/// #822: invalid-email copy matches web ("Enter a valid email address"); the old "Invalid email address" must not return.
final class AuthErrorInvalidEmailCopyTests: XCTestCase {

  func test_invalidEmail_errorDescription_isEnterAValidEmailAddress() {
    let shown = TheRecruitingCompass.AuthError.invalidEmail.errorDescription

    XCTAssertEqual(shown, "Enter a valid email address")
    XCTAssertNotEqual(shown, "Invalid email address")
  }
}
