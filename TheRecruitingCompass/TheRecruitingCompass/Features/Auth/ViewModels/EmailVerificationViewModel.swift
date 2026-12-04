import Foundation
import Observation
import SwiftUI

enum VerificationState: Equatable {
  case pending
  case checking
  case verified
  case error(message: String)
}

@Observable
@MainActor
final class EmailVerificationViewModel {

  // MARK: - State

  var verificationState: VerificationState = .pending
  var errorMessage: String?
  var resendCooldownSeconds: Int = 0
  var canResendEmail: Bool = true

  // MARK: - Private State

  @ObservationIgnored nonisolated(unsafe) private var pollingTask: Task<Void, Never>?
  @ObservationIgnored nonisolated(unsafe) private var cooldownTask: Task<Void, Never>?
  private(set) var currentInterval: TimeInterval
  private let initialInterval: TimeInterval
  private let maxInterval: TimeInterval
  private let maxConsecutiveErrors: Int
  private(set) var consecutiveErrors: Int = 0
  private let cooldownDuration: Int
  private let cooldownInterval: TimeInterval

  private let authManager: any AuthManaging
  private let turnstileTokenProvider: any TurnstileTokenProviding
  private let accountProvisioning: any AccountProvisioning

  // MARK: - Computed Properties

  var userEmail: String? { authManager.user?.email }
  var isVerified: Bool { authManager.user?.emailConfirmedAt != nil }
  var isPolling: Bool { pollingTask != nil }

  /// Player-only drafted sport + grad year threaded from `SignupViewModel`, personalizing the
  /// waiting copy. `nil` unless the signup form captured both.
  var draftedPrimarySport: String?
  var draftedGraduationYear: Int?

  var draftedOnboardingSummary: String? {
    guard let sport = draftedPrimarySport, let gradYear = draftedGraduationYear else { return nil }
    return String(localized: "We'll get you set up for \(sport), Class of \(gradYear) as soon as you confirm.")
  }

  var headlineText: String {
    switch verificationState {
    case .pending, .checking:
      return String(localized: "Verify Your Email")
    case .verified:
      return String(localized: "Verified!")
    case .error:
      return String(localized: "Verification Issue")
    }
  }

  var subtitleText: String {
    switch verificationState {
    case .pending:
      return String(localized: "We've sent a verification link to your email. Click it to verify your account.")
    case .checking:
      return String(localized: "Checking your email verification status...")
    case .verified:
      return String(localized: "Your email has been verified successfully! You can now access the app.")
    case .error:
      return String(localized: "We encountered an issue verifying your email. Please try again.")
    }
  }

  var actionButtonText: String {
    if isVerified {
      return String(localized: "Continue to Dashboard")
    } else if !canResendEmail {
      return String(localized: "Resend Email (Cooldown)")
    } else {
      return String(localized: "Resend Verification Email")
    }
  }

  var isButtonDisabled: Bool {
    if isVerified { return false }
    return !canResendEmail || verificationState == .checking
  }

  var accessibilityLabelForButton: String {
    if isVerified {
      return String(localized: "Continue to dashboard")
    } else if verificationState == .checking {
      return String(localized: "Checking verification status")
    } else {
      return String(localized: "Resend verification email")
    }
  }

  var accessibilityHintForButton: String {
    if isVerified {
      return "Navigate to dashboard"
    } else if !canResendEmail {
      return "Wait \(resendCooldownSeconds) seconds before resending"
    } else {
      return "Send another verification email"
    }
  }

  var shouldShowCooldownText: Bool {
    !canResendEmail && !isVerified
  }

  // MARK: - Initialization

  init(
    authManager: (any AuthManaging)? = nil,
    turnstileTokenProvider: (any TurnstileTokenProviding)? = nil,
    accountProvisioning: (any AccountProvisioning)? = nil,
    draftedPrimarySport: String? = nil,
    draftedGraduationYear: Int? = nil,
    initialPollingInterval: TimeInterval = 2.0,
    maxPollingInterval: TimeInterval = 10.0,
    maxConsecutiveErrors: Int = 3,
    cooldownDuration: Int = 60,
    cooldownInterval: TimeInterval = 1.0
  ) {
    self.authManager = authManager ?? AuthManager.shared
    self.turnstileTokenProvider = turnstileTokenProvider ?? TurnstileTokenProvider.shared
    self.accountProvisioning = accountProvisioning ?? AccountProvisioningService(
      supabaseManager: SupabaseManager.shared,
      preferenceService: PreferenceServiceImpl(supabaseManager: .shared)
    )
    self.draftedPrimarySport = draftedPrimarySport
    self.draftedGraduationYear = draftedGraduationYear
    self.initialInterval = initialPollingInterval
    self.currentInterval = initialPollingInterval
    self.maxInterval = maxPollingInterval
    self.maxConsecutiveErrors = maxConsecutiveErrors
    self.cooldownDuration = cooldownDuration
    self.cooldownInterval = cooldownInterval

    // Check initial verification state
    if isVerified {
      verificationState = .verified
    }
  }

  // MARK: - Public Methods

  func startPolling() {
    guard !isVerified else { return }
    guard pollingTask == nil else { return }

    pollingTask = Task {
      while !Task.isCancelled && !isVerified {
        verificationState = .checking

        await checkVerificationStatus()

        guard !isVerified else { break }
        try? await Task.sleep(for: .seconds(currentInterval))
      }

      if isVerified {
        verificationState = .verified
      }
    }
  }

  func stopPolling() {
    pollingTask?.cancel()
    pollingTask = nil
  }

  func resendVerificationEmail() async {
    guard canResendEmail else { return }
    guard let email = userEmail else { return }

    do {
      let captchaToken = try await turnstileTokenProvider.getToken()
      try await authManager.resendVerificationEmail(email: email, captchaToken: captchaToken)
      errorMessage = nil
      startResendCooldown()
    } catch {
      errorMessage = AuthError.userMessage(
        for: error, fallback: "Couldn't resend the verification email. Check your connection and try again."
      )
    }
  }

  func onAppear() {
    if !isVerified {
      startPolling()
    }
  }

  func onDisappear() {
    stopPolling()
  }

  func dismissError() {
    errorMessage = nil
  }

  // MARK: - Private Methods

  private func checkVerificationStatus() async {
    do {
      let updatedUser = try await authManager.refreshSession()

      if updatedUser.emailConfirmedAt != nil {
        let wasAlreadyVerified = verificationState == .verified
        verificationState = .verified
        if !wasAlreadyVerified {
          await accountProvisioning.flushPendingOnboardingStep1()
        }
      } else {
        verificationState = .pending
      }

      resetBackoff()
    } catch {
      handlePollingError(error)
    }
  }

  private func handlePollingError(_ error: Error) {
    consecutiveErrors += 1

    if consecutiveErrors <= maxConsecutiveErrors {
      applyExponentialBackoff()
      verificationState = .pending
    } else {
      verificationState = .error(message: "Unable to verify email. Please check your connection.")
      errorMessage = AuthError.userMessage(
        for: error, fallback: "Couldn't check your verification status. Check your connection and try again."
      )
      stopPolling()
    }
  }

  private func applyExponentialBackoff() {
    currentInterval = min(currentInterval * 2, maxInterval)
  }

  private func resetBackoff() {
    currentInterval = initialInterval
    consecutiveErrors = 0
  }

  private func startResendCooldown() {
    canResendEmail = false
    resendCooldownSeconds = cooldownDuration
    cooldownTask?.cancel()

    cooldownTask = Task {
      while resendCooldownSeconds > 0 && !Task.isCancelled {
        try? await Task.sleep(for: .seconds(cooldownInterval))
        resendCooldownSeconds -= 1
      }

      if resendCooldownSeconds == 0 && !Task.isCancelled {
        canResendEmail = true
      }
    }
  }

  nonisolated deinit {
    // Cancel tasks (don't call stopPolling here to avoid MainActor crossing)
    pollingTask?.cancel()
    cooldownTask?.cancel()
  }
}
