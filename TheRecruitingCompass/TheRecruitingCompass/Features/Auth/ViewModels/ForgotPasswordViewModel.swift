import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class ForgotPasswordViewModel {

  nonisolated deinit {}
  var state: ForgotPasswordState = .form
  var email = "" {
    didSet { if fieldErrors[.email] != nil { validateEmail() } }
  }
  var fieldErrors: [FormFieldKey: String] = [:]
  var resendCooldownSeconds = 0
  var canResendEmail = true

  private let authManager: any AuthManaging
  private let config: PasswordResetConfig
  private let turnstileTokenProvider: any TurnstileTokenProviding
  @ObservationIgnored private var cooldownTask: Task<Void, Never>?

  var submittedEmail: String {
    if case .emailSent(let email) = state {
      return email
    }
    return ""
  }

  var emailSent: Bool {
    if case .emailSent = state {
      return true
    }
    return false
  }

  var errorMessage: String? {
    if case .error(let message) = state {
      return message
    }
    return nil
  }

  var isLoading: Bool {
    state == .sending
  }

  var isFormValid: Bool {
    !email.trimmingCharacters(in: .whitespaces).isEmpty && fieldErrors.isEmpty
  }

  var isButtonDisabled: Bool {
    isLoading
  }

  init(
    authManager: (any AuthManaging)? = nil,
    config: PasswordResetConfig? = nil,
    turnstileTokenProvider: (any TurnstileTokenProviding)? = nil
  ) {
    self.authManager = authManager ?? AuthManager.shared
    self.config = config ?? .default
    self.turnstileTokenProvider = turnstileTokenProvider ?? TurnstileTokenProvider.shared
  }

  func validateEmail() {
    updateFieldValidation(
      FieldValidationInput(
        field: .email,
        value: email,
        validator: FormValidator.validateEmail(_:)
      ),
      &fieldErrors
    )
  }

  func sendResetLink() async {
    guard !isLoading else { return }
    guard validateAndPrepareForm() else { return }

    state = .sending

    do {
      try await executeSendReset(for: email)
      handleSendResetSuccess(for: email)
    } catch {
      handleSendResetError(error)
    }
  }

  func resendResetLink() async {
    guard canResendEmail else { return }

    state = .sending

    do {
      try await executeSendReset(for: submittedEmail)
      startResendCooldown()
    } catch {
      handleSendResetError(error)
    }
  }

  func resetForm() {
    state = .form
    fieldErrors = [:]
  }

  func dismissError() {
    state = .form
  }

  func errorBinding(for key: FormFieldKey) -> Binding<String?> {
    Binding(
      get: { self.fieldErrors[key] },
      set: { self.fieldErrors[key] = $0 }
    )
  }

  // MARK: - Private Helpers

  private func validateAndPrepareForm() -> Bool {
    validateEmail()
    return isFormValid
  }

  private func executeSendReset(for email: String) async throws {
    let captchaToken = try await turnstileTokenProvider.getToken()
    try await authManager.resetPasswordForEmail(email: email, captchaToken: captchaToken)
  }

  private func handleSendResetSuccess(for email: String) {
    state = .emailSent(submittedEmail: email)
  }

  private func handleSendResetError(_ error: Error) {
    let errorInfo = mapAuthError(
      error, fallback: "Couldn't send the reset email. Check your connection and try again."
    )
    state = .error(message: errorInfo.userMessage)
  }

  private func startResendCooldown() {
    canResendEmail = false
    resendCooldownSeconds = config.resendCooldownDuration

    cooldownTask?.cancel()
    cooldownTask = Task { @MainActor in
      for remaining in stride(from: config.resendCooldownDuration, through: 0, by: -1) {
        resendCooldownSeconds = remaining
        if remaining > 0 {
          try? await Task.sleep(for: .seconds(config.timerInterval))
        }
      }
      canResendEmail = true
    }
  }

}
