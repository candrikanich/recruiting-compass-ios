import Auth
import Foundation

/// Classifies errors thrown by Supabase Auth so callers can branch without reading error prose.
///
/// The typed `errorCode` is the locale-independent signal and is always preferred. Message matching
/// remains as a fallback for two cases we cannot rule out: GoTrue deployments old enough to omit
/// stable error codes, and errors that reach us wrapped rather than as a typed `Auth.AuthError`.
enum SupabaseAuthErrors {

  /// Supabase's `AuthError` shares its name with the app's own, so it must be module-qualified.
  private static func errorCode(of error: Error) -> Auth.ErrorCode? {
    (error as? Auth.AuthError)?.errorCode
  }

  /// The app error a failed password sign-in should surface, or nil to leave the error to the caller.
  /// The SDK's prose ("Invalid login credentials") never matched LoginViewModel's patterns, so a wrong
  /// password fell through to a generic "An error occurred" (#406).
  static func signInError(for error: Error) -> AuthError? {
    if let code = errorCode(of: error) {
      switch code {
      case .invalidCredentials: return .invalidCredentials
      case .emailNotConfirmed: return .emailNotVerified
      case .overRequestRateLimit: return .tooManyAttempts(retryAfter: nil)
      case .captchaFailed: return .captchaFailed
      default: return nil
      }
    }
    return error.localizedDescription.lowercased().contains("invalid login credentials") ? .invalidCredentials : nil
  }

  /// The app error a failed `auth.update(user:)` password change should surface. Token failures keep their
  /// own copy; `weak_password` never leaks Supabase's prose, only the breach vs too-easy distinction.
  static func updatePasswordError(for error: Error) -> AuthError {
    if isWeakPassword(error) {
      return weakPasswordReasons(of: error).contains("pwned") ? .passwordBreached : .passwordTooEasyToGuess
    }
    if isInvalidToken(error) { return .invalidResetToken }
    if isExpiredToken(error) { return .expiredResetToken }
    return .serverError("Failed to update password")
  }

  private static func isWeakPassword(_ error: Error) -> Bool {
    errorCode(of: error) == .weakPassword
  }

  private static func weakPasswordReasons(of error: Error) -> [String] {
    guard case .weakPassword(_, let reasons)? = error as? Auth.AuthError else { return [] }
    return reasons
  }

  static func isUserNotFound(_ error: Error) -> Bool {
    if let code = errorCode(of: error) {
      return code == .userNotFound
    }
    let description = error.localizedDescription.lowercased()
    return description.contains("not found") || description.contains("no user")
  }

  static func isInvalidToken(_ error: Error) -> Bool {
    if let code = errorCode(of: error) {
      switch code {
      case .badJWT, .invalidJWT, .badCodeVerifier, .flowStateNotFound:
        return true
      default:
        return false
      }
    }
    let description = error.localizedDescription.lowercased()
    return description.contains("invalid") || description.contains("token")
  }

  static func isExpiredToken(_ error: Error) -> Bool {
    if let code = errorCode(of: error) {
      switch code {
      case .sessionExpired, .otpExpired, .flowStateExpired:
        return true
      default:
        return false
      }
    }
    return error.localizedDescription.lowercased().contains("expired")
  }
}
