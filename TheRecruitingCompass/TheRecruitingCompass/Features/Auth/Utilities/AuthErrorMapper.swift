import Foundation

struct AuthErrorMappingResult {
  let userMessage: String
  let isDismissible: Bool
  let requiresAction: Bool
}

/// `fallback` is the caller's sentence naming the action that failed. It replaces the text of errors that carry
/// none we may show (`AuthError.serverError`/`.unknown`, anything that is not an `AuthError`).
func mapAuthError(_ error: Error, fallback: String) -> AuthErrorMappingResult {
  guard let authError = error as? AuthError else {
    return AuthErrorMappingResult(userMessage: fallback, isDismissible: true, requiresAction: false)
  }
  return mapAuthErrorCases(authError, message: AuthError.userMessage(for: error, fallback: fallback))
}

private func mapAuthErrorCases(_ error: AuthError, message: String) -> AuthErrorMappingResult {
  switch error {
  case .resetEmailNotFound:
    return AuthErrorMappingResult(
      userMessage: message,
      isDismissible: true,
      requiresAction: true
    )

  case .networkError:
    return AuthErrorMappingResult(
      userMessage: message,
      isDismissible: true,
      requiresAction: false
    )

  case .invalidResetToken, .expiredResetToken:
    return AuthErrorMappingResult(
      userMessage: message,
      isDismissible: true,
      requiresAction: true
    )

  case .passwordTooWeak:
    return AuthErrorMappingResult(
      userMessage: message,
      isDismissible: true,
      requiresAction: true
    )

  default:
    return AuthErrorMappingResult(
      userMessage: message,
      isDismissible: true,
      requiresAction: false
    )
  }
}
