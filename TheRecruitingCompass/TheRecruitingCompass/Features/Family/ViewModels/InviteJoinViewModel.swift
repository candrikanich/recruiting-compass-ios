import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "InviteJoinViewModel"
)

enum InviteJoinState: Equatable {
  case loading
  case loaded(InviteDetails)
  case error(InviteError)
  case declined
}

@Observable
@MainActor
final class InviteJoinViewModel {

  nonisolated deinit {}
  var state: InviteJoinState = .loading
  var isAccepting = false
  var isDeclining = false
  var navigateToDashboard = false
  var errorMessage: String?

  var showSuccessToast = false
  var successMessage: String?

  var loginEmail: String = ""
  var loginPassword: String = ""

  var signupFirstName: String = ""
  var signupLastName: String = ""
  /// Nil until picked: assuming 18 would treat an invited minor as an adult.
  var signupDateOfBirth: Date? {
    didSet { if signupDateOfBirth != oldValue { signupMarketingOptIn = false } }
  }
  var signupPassword: String = ""
  var signupConfirmPassword: String = ""
  var signupAgreeToTerms = false
  /// Marketing email consent (web #1066) — unchecked by default, cleared on DOB change.
  var signupMarketingOptIn = false
  var signupError: String?

  // Shown after signupAndConnect() succeeds for a player invite, letting the player confirm (or
  // correct) the birthday their parent entered during onboarding before landing on the dashboard.
  var showBirthdayConfirmStep = false
  var confirmedDateOfBirth: Date = Calendar.current.date(byAdding: .year, value: -18, to: .now) ?? .now
  var dateOfBirthWasPrefilled = false
  var birthdayConfirmError: String?
  var isConfirmingBirthday = false
  var showBirthdaySaveFailedToast = false
  var birthdaySaveFailedMessage: String?

  // GET /api/family/invite/:token deliberately withholds emailExists (no
  // account-existence disclosure pre-acceptance — see InviteDetails), so it
  // always decodes false, defaulting every unauthenticated invitee to the
  // signup form. An existing user hitting that default gets a duplicate-
  // account error from signup with no way to switch to login (#151 review).
  // nil = use that default; an explicit value overrides it via the toggle
  // link in each section.
  var authModeOverride: Bool?

  private let token: String
  private let familyService: any FamilyManaging
  private let authManager: any AuthManaging
  private let turnstileTokenProvider: any TurnstileTokenProviding
  private let profileService: any ProfileManaging

  var isAuthenticated: Bool { authManager.isAuthenticated }

  // No explicit timeZone: DatePicker's underlying Date represents local midnight for the
  // selected calendar day, so formatting/parsing must use the device's local timezone
  // (matching COPPAHelper's parser) — forcing GMT shifts the day for any device not on UTC.
  private static var dateOnlyFormatter: DateFormatter {
    COPPAHelper.makeDateOfBirthFormatter()
  }

  var inviteDetails: InviteDetails? {
    if case .loaded(let d) = state { return d }
    return nil
  }

  /// The invite fixes the role; only parents and 18+ players see the marketing opt-in (web #1066).
  var isMarketingOptInVisible: Bool {
    guard let invite = inviteDetails else { return false }
    let role = UserRole(rawValue: invite.role) ?? .player
    return MarketingEligibility.isEligible(role: role, dateOfBirth: signupDateOfBirth)
  }

  /// Whether the unauthenticated invitee should see the login form (vs.
  /// signup). Prefers the user's manual choice over the server's
  /// (deliberately always-false) emailExists hint.
  func showsLoginSection(for invite: InviteDetails) -> Bool {
    authModeOverride ?? invite.emailExists
  }

  init(
    token: String,
    familyService: (any FamilyManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    turnstileTokenProvider: (any TurnstileTokenProviding)? = nil,
    profileService: (any ProfileManaging)? = nil
  ) {
    self.token = token
    self.familyService = familyService ?? FamilyServiceImpl(supabaseManager: .shared)
    self.authManager = authManager ?? AuthManager.shared
    self.turnstileTokenProvider = turnstileTokenProvider ?? TurnstileTokenProvider.shared
    self.profileService = profileService ?? ProfileServiceImpl(supabaseManager: .shared)
  }

  func loadInvite() async {
    state = .loading
    do {
      let details = try await familyService.lookupInviteByToken(token)
      state = .loaded(details)
      loginEmail = details.email
      if let prefill = details.prefill {
        signupFirstName = prefill.firstName
        signupLastName = prefill.lastName
      }
    } catch let err as InviteError {
      state = .error(err)
    } catch {
      logger.error("lookupInviteByToken: \(error.localizedDescription)")
      state = .error(.serverError(error.localizedDescription))
    }
  }

  func accept() async {
    errorMessage = nil
    isAccepting = true
    defer { isAccepting = false }

    do {
      if authManager.isAuthenticated {
        try await familyService.acceptInvite(token: token)
      } else {
        let captchaToken = try await turnstileTokenProvider.getToken()
        // Accepting the invite must run BEFORE authManager publishes isAuthenticated: it's what
        // triggers the server's hydrateAthleteFromPendingDetails() write (sport/gradYear/position
        // into the same user_preferences row iOS reads), and the onboarding gate reads that row
        // the instant isAuthenticated flips true. See signupAndConnect()'s matching comment.
        // beforePublish is throwing: a failed acceptInvite aborts login() itself, so
        // isAuthenticated never publishes true for an invite that didn't actually get accepted.
        try await authManager.login(
          email: loginEmail, password: loginPassword, captchaToken: captchaToken,
          beforePublish: { [weak self] in
            guard let self else { return }
            try await self.familyService.acceptInvite(token: self.token)
          }
        )
      }
      successMessage = "You're connected!"
      showSuccessToast = true
      try? await Task.sleep(for: .milliseconds(1500))
      navigateToDashboard = true
    } catch let err as InviteError {
      errorMessage = err.errorDescription
    } catch {
      logger.error("acceptInvite: \(error.localizedDescription)")
      errorMessage = Self.acceptErrorMessage(for: error)
    }
  }

  func signupAndConnect() async {
    guard let invite = inviteDetails else { return }
    signupError = nil

    let first = signupFirstName.trimmingCharacters(in: .whitespaces)
    let last = signupLastName.trimmingCharacters(in: .whitespaces)
    let role = UserRole(rawValue: invite.role) ?? .player
    let dobString = signupDateOfBirth.map { Self.dateOnlyFormatter.string(from: $0) }

    if let validationError = signupValidationError(first: first, last: last, role: role, dobString: dobString) {
      signupError = validationError
      return
    }

    isAccepting = true
    defer { isAccepting = false }

    var acceptResult: Result<AcceptInviteResponse, Error>?
    do {
      let fullName = "\(first) \(last)"
      let captchaToken = try await turnstileTokenProvider.getToken()
      // Accepting the invite must run BEFORE authManager publishes isAuthenticated: it's what
      // triggers the server's hydrateAthleteFromPendingDetails() write (sport/gradYear/position
      // into the same user_preferences row iOS reads), and the onboarding gate reads that row
      // the instant isAuthenticated flips true. The unauthenticated invite-preview lookup
      // (loadInvite/InviteDetails.prefill) never carries this player data — Athlete PII is only
      // released here, after the authenticated caller has proven they're the invitee — so there
      // is nothing for signupAndConnect to pass into signup()'s own pending_* metadata.
      // A failed acceptInvite does NOT abort signup (the account already exists); see beforePublish below.
      try await authManager.signup(
        email: invite.email,
        password: signupPassword,
        fullName: fullName,
        role: role,
        familyCode: nil,
        dateOfBirth: role == .player ? dobString : nil,
        graduationYear: nil,
        primarySport: nil,
        gender: nil,
        zipCode: nil,
        captchaToken: captchaToken,
        // This account's email_verified_at is stamped by acceptInvite() in beforePublish
        // below the instant the invite is accepted — skip the verify-email flow entirely
        // (mirrors web's join.vue invite-signup call), matching accept.post.ts:103-111.
        skipVerificationEmail: true,
        marketingEmailOptIn: isMarketingOptInVisible ? signupMarketingOptIn : nil,
        beforePublish: { [weak self] in
          guard let self else { return }
          // The account exists once signUp returns. Swallow an accept failure here so signup still
          // publishes the session; the user then retries accept (or closes) while signed in,
          // instead of hitting a duplicate-account error on a re-signup.
          acceptResult = await self.attemptAccept()
        }
      )

      let acceptResponse: AcceptInviteResponse?
      switch acceptResult {
      case .failure(let failure):
        logger.error("signupAndConnect: account created, accept failed: \(failure.localizedDescription)")
        errorMessage = Self.acceptErrorMessage(for: failure)
        return
      case .success(let response): acceptResponse = response
      case nil: acceptResponse = nil
      }

      successMessage = "You're connected!"
      showSuccessToast = true
      try? await Task.sleep(for: .milliseconds(1500))

      if role == .player {
        prefillBirthdayConfirmStep(from: acceptResponse)
        showBirthdayConfirmStep = true
      } else {
        navigateToDashboard = true
      }
    } catch {
      logger.error("signupAndConnect: \(error.localizedDescription)")
      signupError = AuthError.userMessage(
        for: error, fallback: "Couldn't create your account. Check your connection and try again."
      )
    }
  }

  private func signupValidationError(first: String, last: String, role: UserRole, dobString: String?) -> String? {
    if first.isEmpty || last.isEmpty { return "Please enter your first and last name" }
    if role == .player {
      guard let dobString else { return "Enter your date of birth" }
      if COPPAHelper.isUnderAge(dobString) { return "Athletes must be 13 or older" }
    }
    if signupPassword != signupConfirmPassword { return "Passwords don't match" }
    if signupPassword.count < 8 { return "Password must be at least 8 characters" }
    if !signupAgreeToTerms { return "Please agree to the Terms and Privacy Policy" }
    return nil
  }

  private func attemptAccept() async -> Result<AcceptInviteResponse, Error> {
    do {
      return .success(try await familyService.acceptInvite(token: token))
    } catch {
      return .failure(error)
    }
  }

  private static func acceptErrorMessage(for error: Error) -> String {
    let fallback = "Couldn't connect you to the family. Check your connection and try again."
    return error is AuthError
      ? AuthError.userMessage(for: error, fallback: fallback)
      : FamilyError.userMessage(for: error, fallback: fallback)
  }

  private func prefillBirthdayConfirmStep(from response: AcceptInviteResponse?) {
    if let dobString = response?.prefill?.dateOfBirth,
       let date = Self.dateOnlyFormatter.date(from: dobString) {
      confirmedDateOfBirth = date
      dateOfBirthWasPrefilled = true
    } else if let signupDateOfBirth {
      // No parent-entered value to prefill — use what the player entered on the signup form.
      confirmedDateOfBirth = signupDateOfBirth
      dateOfBirthWasPrefilled = false
    }
  }

  /// Persists the (possibly edited) confirmed birthday, then proceeds to the dashboard.
  /// Fails open on a network/server error — a DOB PATCH failure should never strand the
  /// player on this screen.
  func confirmBirthday() async {
    birthdayConfirmError = nil
    let dobString = Self.dateOnlyFormatter.string(from: confirmedDateOfBirth)

    if COPPAHelper.isUnderAge(dobString) {
      birthdayConfirmError = "Athletes must be 13 or older"
      return
    }

    isConfirmingBirthday = true
    defer { isConfirmingBirthday = false }

    do {
      let fullName = "\(signupFirstName.trimmingCharacters(in: .whitespaces)) \(signupLastName.trimmingCharacters(in: .whitespaces))"
      try await profileService.updatePersonalInfo(fullName: fullName, dateOfBirth: dobString)
    } catch {
      logger.error("confirmBirthday: failed to persist DOB, continuing anyway: \(error.localizedDescription)")
      // Tell the player their edit didn't save, but never block reaching the dashboard over it —
      // they can retry from their profile. Toast is on InviteJoinView, shown right before dismiss.
      if case ProfileServiceError.dateOfBirth(let serverMessage) = error {
        birthdaySaveFailedMessage = serverMessage
      } else {
        birthdaySaveFailedMessage = "Couldn't save your birthday. You can update it later in your profile."
      }
      showBirthdaySaveFailedToast = true
      try? await Task.sleep(for: .milliseconds(1200))
    }

    showBirthdayConfirmStep = false
    navigateToDashboard = true
  }

  func decline() async {
    isDeclining = true
    defer { isDeclining = false }
    do {
      try await familyService.declineInvite(token: token)
      state = .declined
    } catch {
      logger.error("declineInvite: \(error.localizedDescription)")
      errorMessage = "Couldn't decline the invite. Check your connection and try again."
    }
  }

}
