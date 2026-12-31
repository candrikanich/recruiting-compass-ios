import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "AthleteConfirmationViewModel"
)

/// Drives the dashboard's prompt for a parent to confirm an athlete in their family. Mirrors web's
/// `GuardianConfirmPrompt.vue`.
@Observable
@MainActor
final class AthleteConfirmationViewModel {
  nonisolated deinit {}

  enum ResendState: Equatable { case idle, sending, sent, failed }

  /// The athlete whose form is open. Agreement and errors belong to one opening of one athlete's form.
  var selected: UnconfirmedAthlete? {
    didSet {
      consentAccepted = false
      consentError = nil
      errorMessage = nil
    }
  }
  var consentAccepted = false {
    didSet { if consentAccepted { consentError = nil } }
  }
  private(set) var consentError: String? {
    didSet { if let consentError { announcer.announce(consentError) } }
  }
  private(set) var errorMessage: String? {
    didSet { if let errorMessage { announcer.announce(errorMessage) } }
  }
  private(set) var isSubmitting = false
  private(set) var resendState = ResendState.idle

  private var account: String?
  private var loadedAthletes: [UnconfirmedAthlete] = []
  private(set) var emailVerified = false
  private var successMessage: String?
  /// Bumped on an account change, so work started for the last account leaves this one alone.
  private var accountGeneration = 0
  /// Bumped by each load and each confirmation, so only the newest answer about the list is kept.
  private var loadGeneration = 0

  private let guardianService: any GuardianManaging
  private let emailVerificationService: any EmailVerificationManaging
  private let authManager: any AuthManaging
  private let announcer: any AccessibilityAnnouncing

  private static let confirmFailed = "Couldn't confirm this account. Try again in a moment."
  static let resendFailedMessage = "We couldn't send that email. Please try again shortly."
  static let resendSentMessage = "Sent!"

  /// The signed-in account that can have athletes to confirm, if any.
  var parentAccountId: String? {
    authManager.user?.role == .parent ? authManager.user?.id : nil
  }

  /// Whether what is held belongs to whoever is signed in now.
  private var isCurrentAccount: Bool { account != nil && account == parentAccountId }

  var athletes: [UnconfirmedAthlete] { isCurrentAccount ? loadedAthletes : [] }
  var confirmedMessage: String? { isCurrentAccount ? successMessage : nil }
  var asksToVerifyEmail: Bool { !athletes.isEmpty && !emailVerified }

  var verifyPrompt: String {
    let names = athletes.map(Self.name(of:)).formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    return "Verify your email address to confirm \(names). Check your inbox for the link."
  }

  init(
    guardianService: (any GuardianManaging)? = nil,
    emailVerificationService: (any EmailVerificationManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    announcer: (any AccessibilityAnnouncing)? = nil
  ) {
    self.guardianService = guardianService ?? GuardianServiceImpl()
    self.emailVerificationService = emailVerificationService ?? EmailVerificationServiceImpl()
    self.authManager = authManager ?? AuthManager.shared
    self.announcer = announcer ?? AccessibilityAnnouncer()
  }

  static func name(of athlete: UnconfirmedAthlete) -> String { athlete.name ?? "your athlete" }

  /// A failed load keeps what is already on screen.
  func load() async {
    if account != parentAccountId { reset() }
    guard let requester = account else { return }
    loadGeneration += 1
    let generation = loadGeneration
    guard let token = await authManager.currentAccessToken(), generation == loadGeneration else { return }
    do {
      let pending = try await guardianService.fetchPendingConfirmations(accessToken: token)
      guard generation == loadGeneration, requester == parentAccountId else { return }
      loadedAthletes = pending.athletes
      emailVerified = pending.emailVerified
      closeFormIfUnavailable()
    } catch {
      logger.warning("Could not check for athletes to confirm: \(error.localizedDescription)")
    }
  }

  private func reset() {
    accountGeneration += 1
    loadGeneration += 1
    account = parentAccountId
    loadedAthletes = []
    emailVerified = false
    selected = nil
    successMessage = nil
    isSubmitting = false
    resendState = .idle
  }

  /// Another parent may have confirmed the athlete whose form is open.
  private func closeFormIfUnavailable() {
    guard let selected, !isSubmitting else { return }
    if !emailVerified || !loadedAthletes.contains(where: { $0.id == selected.id }) {
      self.selected = nil
    }
  }

  func confirm() async {
    guard !isSubmitting, isCurrentAccount, let athlete = selected else { return }
    errorMessage = nil
    guard requireConsent(for: athlete) else { return }

    isSubmitting = true
    let generation = accountGeneration
    let requester = account
    defer { if generation == accountGeneration { isSubmitting = false } }

    let token = await authManager.currentAccessToken()
    guard generation == accountGeneration, requester == parentAccountId, selected?.id == athlete.id else { return }
    // Asked again: the box can be unticked while the token renews.
    guard requireConsent(for: athlete) else { return }
    guard let token else {
      errorMessage = Self.confirmFailed
      return
    }

    do {
      try await guardianService.confirmAthlete(
        accessToken: token, playerId: athlete.id, consentAccepted: consentAccepted)
      guard generation == accountGeneration, requester == parentAccountId else { return }
      loadGeneration += 1
      loadedAthletes.removeAll { $0.id == athlete.id }
      selected = nil
      let name = Self.name(of: athlete)
      let message = "\(name.prefix(1).uppercased())\(name.dropFirst())'s account is confirmed."
      successMessage = message
      announcer.announce(message)
    } catch {
      logger.error("Failed to confirm athlete: \(error.localizedDescription)")
      guard generation == accountGeneration, requester == parentAccountId else { return }
      show(error, for: athlete)
    }
  }

  private func requireConsent(for athlete: UnconfirmedAthlete) -> Bool {
    guard !consentAccepted else { return true }
    consentError = Self.tickTheBox(for: athlete)
    return false
  }

  private static func tickTheBox(for athlete: UnconfirmedAthlete) -> String {
    "Please tick the box to confirm \(name(of: athlete))'s account."
  }

  private func show(_ error: Error, for athlete: UnconfirmedAthlete) {
    switch error as? GuardianConfirmRefusal {
    case .consentRequired:
      consentError = Self.tickTheBox(for: athlete)
    case .emailNotVerified:
      errorMessage = "Verify your email address first, then confirm."
    case .notInPlayerFamily:
      errorMessage = "You're not listed as a parent or guardian in this athlete's family."
    case .notParent:
      errorMessage = "Confirm this account from a parent or guardian account, not an athlete account."
    case .playerNotEligible:
      errorMessage = "This account can't be confirmed here. Confirmation is for athletes aged 13 to 17 with a date "
        + "of birth on file."
    case nil:
      errorMessage = Self.confirmFailed
    }
  }

  func dismissConfirmedMessage() {
    successMessage = nil
  }

  func resendVerificationEmail() async {
    guard resendState != .sending, isCurrentAccount else { return }
    resendState = .sending
    let generation = accountGeneration
    let token = await authManager.currentAccessToken()
    guard generation == accountGeneration else { return }
    var sent = false
    if let token {
      do {
        try await emailVerificationService.resend(accessToken: token)
        sent = true
      } catch {
        logger.error("Failed to resend verification email: \(error.localizedDescription)")
      }
    }
    guard generation == accountGeneration else { return }
    resendState = sent ? .sent : .failed
    announcer.announce(sent ? Self.resendSentMessage : Self.resendFailedMessage)
  }
}
