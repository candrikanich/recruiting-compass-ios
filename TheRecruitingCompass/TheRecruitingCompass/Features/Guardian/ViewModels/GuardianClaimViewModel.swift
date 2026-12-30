import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "GuardianClaimViewModel"
)

enum GuardianClaimState: Equatable {
  case loading
  case loaded(GuardianClaimDetails)
  case error(String)
  case confirmed
}

/// Drives the guardian-facing confirmation screen reached via a
/// `/guardian/claim/:token` link. Mirrors web's
/// `pages/guardian/claim/[token].vue` and structurally follows
/// `InviteJoinViewModel` (resolve token → sign in if needed → confirm).
@Observable
@MainActor
final class GuardianClaimViewModel {
  nonisolated deinit {}

  var state: GuardianClaimState = .loading
  var isConfirming = false
  var loginEmail = ""
  var loginPassword = ""
  var errorMessage: String? {
    didSet { if let errorMessage { announcer.announce(errorMessage) } }
  }

  /// A guardian with no account creates one here rather than from the app's sign-in screen: only this path signs
  /// up with `skipVerificationEmail: true`, which makes the server join them to the player's family instead of
  /// giving them a solo one on top of it (ios#456).
  var isCreatingAccount = true
  var signupFirstName = ""
  var signupLastName = ""
  var signupPassword = ""
  var signupConfirmPassword = ""
  /// The guardian's consent box. No account is created, signed in or confirmed while it is unticked.
  var consentAccepted = false {
    didSet { if consentAccepted { consentError = nil } }
  }
  private(set) var consentError: String?

  private let token: String
  private let guardianService: any GuardianManaging
  private let authManager: any AuthManaging
  private let turnstileTokenProvider: any TurnstileTokenProviding
  private let announcer: any AccessibilityAnnouncing

  var isAuthenticated: Bool { authManager.isAuthenticated }

  var claimDetails: GuardianClaimDetails? {
    if case .loaded(let details) = state { return details }
    return nil
  }

  /// True when a session is authenticated AND it's the guardian this claim names — not the
  /// player, not another guardian. Without this check, `confirm()` would silently send a
  /// non-matching session's token to an endpoint the server rejects, with no path in this
  /// sheet to sign out and switch accounts.
  var isAuthenticatedAsGuardian: Bool {
    guard let details = claimDetails, let email = authManager.user?.email else { return false }
    return email.trimmingCharacters(in: .whitespaces).lowercased()
      == details.guardianEmail.trimmingCharacters(in: .whitespaces).lowercased()
  }

  func signOutToSwitchAccount() async {
    try? await authManager.logout()
  }

  init(
    token: String,
    guardianService: (any GuardianManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    turnstileTokenProvider: (any TurnstileTokenProviding)? = nil,
    announcer: (any AccessibilityAnnouncing)? = nil
  ) {
    self.token = token
    self.guardianService = guardianService ?? GuardianServiceImpl()
    self.authManager = authManager ?? AuthManager.shared
    self.turnstileTokenProvider = turnstileTokenProvider ?? TurnstileTokenProvider.shared
    self.announcer = announcer ?? AccessibilityAnnouncer()
  }

  private static let loadFailed = "Couldn't load this confirmation link. Check your connection and try again."
  private static let confirmFailed = "Couldn't confirm this account. Check your connection and try again."

  func load() async {
    state = .loading
    do {
      let details = try await guardianService.resolveClaim(token: token)
      state = .loaded(details)
      loginEmail = details.guardianEmail
    } catch {
      logger.error("resolveClaim failed: \(error.localizedDescription)")
      state = .error(
        (error as? GuardianServiceError)?.message(fallback: Self.loadFailed) ?? Self.loadFailed
      )
    }
  }

  /// The server answers a taken email and any other creation failure identically (no account-existence oracle), so
  /// these outcomes can't be told apart: point the guardian at the sign-in form rather than at their connection.
  private static let signupMaybeExists =
    "Couldn't create an account with this email. If you already have one, sign in below."

  private func requireConsent(for details: GuardianClaimDetails) -> Bool {
    guard !consentAccepted else { return true }
    let message = "Please tick the box to confirm \(details.playerName)'s account."
    consentError = message
    announcer.announce(message)
    return false
  }

  func createAccountAndConfirm() async {
    guard !isConfirming, let details = claimDetails else { return }
    errorMessage = nil
    let hasConsent = requireConsent(for: details)
    let first = signupFirstName.trimmingCharacters(in: .whitespaces)
    let last = signupLastName.trimmingCharacters(in: .whitespaces)
    if let validationError = signupValidationError(first: first, last: last) {
      errorMessage = validationError
      return
    }
    guard hasConsent else { return }

    isConfirming = true
    do {
      let captchaToken = try await turnstileTokenProvider.getToken()
      try await authManager.signup(
        email: details.guardianEmail,
        password: signupPassword,
        fullName: "\(first) \(last)",
        role: .parent,
        familyCode: nil,
        dateOfBirth: nil,
        graduationYear: nil,
        primarySport: nil,
        gender: nil,
        zipCode: nil,
        captchaToken: captchaToken,
        skipVerificationEmail: true,
        marketingEmailOptIn: nil,
        beforePublish: nil
      )
    } catch {
      logger.error("claim signup failed: \(error.localizedDescription)")
      if Self.signupMayMeanAccountExists(error) {
        errorMessage = Self.signupMaybeExists
        isCreatingAccount = false
      } else {
        errorMessage = AuthError.userMessage(for: error, fallback: Self.signupMaybeExists)
      }
      isConfirming = false
      return
    }
    isConfirming = false
    // The account exists now; a failed accept leaves the guardian signed in so Confirm can retry it.
    await confirm()
  }

  private static func signupMayMeanAccountExists(_ error: Error) -> Bool {
    switch error as? AuthError {
    case .none, .some(.serverError), .some(.unknown), .some(.emailAlreadyRegistered): return true
    default: return false
    }
  }

  private func signupValidationError(first: String, last: String) -> String? {
    if first.isEmpty || last.isEmpty { return "Please enter your first and last name" }
    if signupPassword != signupConfirmPassword { return "Passwords don't match" }
    if signupPassword.count < 8 { return "Password must be at least 8 characters" }
    return nil
  }

  func confirm() async {
    guard !isConfirming, let details = claimDetails else { return }
    errorMessage = nil
    guard requireConsent(for: details) else { return }
    isConfirming = true
    defer { isConfirming = false }

    do {
      if !authManager.isAuthenticated {
        let captchaToken = try await turnstileTokenProvider.getToken()
        try await authManager.login(email: loginEmail, password: loginPassword, captchaToken: captchaToken, beforePublish: nil)
      }
      guard isAuthenticatedAsGuardian, let accessToken = await authManager.currentAccessToken() else {
        errorMessage = "Please sign in with the guardian email this claim was sent to."
        return
      }
      // Asked again: the box can be unticked while sign-in or the token renewal is in flight.
      guard requireConsent(for: details) else { return }
      _ = try await guardianService.acceptClaim(token: token, accessToken: accessToken, consentAccepted: consentAccepted)
      state = .confirmed
    } catch {
      logger.error("acceptClaim failed: \(error.localizedDescription)")
      errorMessage = error is AuthError
        ? AuthError.userMessage(for: error, fallback: Self.confirmFailed)
        : (error as? GuardianServiceError)?.message(fallback: Self.confirmFailed) ?? Self.confirmFailed
    }
  }
}
