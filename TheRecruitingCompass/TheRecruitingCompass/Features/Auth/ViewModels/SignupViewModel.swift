import Foundation
import OSLog
import SwiftUI
import Observation

private let signupLogger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SignupViewModel")

@Observable
@MainActor
final class SignupViewModel {

  nonisolated deinit {}
  // MARK: - Two-Step State

  var selectedRole: UserRole? {
    didSet { if selectedRole != oldValue { marketingOptIn = false } }
  }
  var showForm = false

  // MARK: - Form Fields

  var firstName = "" {
    didSet { recheck(.firstName, validateFirstName) }
  }
  var lastName = "" {
    didSet { recheck(.lastName, validateLastName) }
  }
  var email = "" {
    didSet {
      recheck(.email, validateEmail)
      recheck(.guardianEmail, validateGuardianEmail)
    }
  }
  /// Nil until picked: an assumed date would route an adult through the minor signup (ios#277).
  var dateOfBirth: Date? {
    didSet { if dateOfBirth != oldValue { marketingOptIn = false } }
  }
  var password = "" {
    didSet {
      recheck(.password, validatePassword)
      recheck(.confirmPassword, validateConfirmPassword)
    }
  }
  var confirmPassword = "" {
    didSet { recheck(.confirmPassword, validateConfirmPassword) }
  }
  var familyCode = "" {
    didSet { recheck(.familyCode, validateFamilyCode) }
  }
  var termsAccepted = false
  /// Marketing email consent (web #1066): optional, unchecked by default, and cleared whenever
  /// role or DOB changes so a choice made under one eligibility state never carries to another.
  var marketingOptIn = false
  /// Only shown for players aged 13-17 (see `isMinorSignup`) — optional. A
  /// player who leaves this blank can invite a guardian later from the
  /// dashboard (parity with web's guardian-optional signup wizard).
  var guardianEmail = "" {
    didSet { recheck(.guardianEmail, validateGuardianEmail) }
  }

  // Player-only onboarding step 1, captured here so a confirming player isn't re-asked.
  // See planning/iOS_SPEC_preconfirm-onboarding-step1-2026-09-11.md.
  var graduationYear: Int?
  var primarySport = ""
  var gender = ""
  var zipCode = "" {
    didSet { recheck(.zipCode, validateZipCode) }
  }

  // MARK: - UI State

  var isLoading = false
  var errorMessage: String?
  /// Turns the blocker into an error once someone has tried to submit past it.
  var submitWasBlocked = false
  var fieldErrors: [FormFieldKey: String] = [:]
  var shouldNavigateToVerifyEmail = false

  private let authManager: any AuthManaging
  private let guardianService: any GuardianManaging
  private let turnstileTokenProvider: any TurnstileTokenProviding
  private let formValidator = FormValidator.self

  private var trimmedFirstName: String {
    firstName.trimmingCharacters(in: .whitespaces)
  }

  private var trimmedLastName: String {
    lastName.trimmingCharacters(in: .whitespaces)
  }

  /// Combined full name sent to the backend (Supabase `full_name`).
  /// Mirrors web behavior where first and last name fields are concatenated.
  var fullName: String {
    switch (trimmedFirstName.isEmpty, trimmedLastName.isEmpty) {
    case (false, false):
      return "\(trimmedFirstName) \(trimmedLastName)"
    case (false, true):
      return trimmedFirstName
    case (true, false):
      return trimmedLastName
    default:
      return ""
    }
  }

  private static let dobFormatter = COPPAHelper.makeDateOfBirthFormatter()

  private var dobString: String? {
    dateOfBirth.map { Self.dobFormatter.string(from: $0) }
  }

  var isFormValid: Bool {
    guard let role = selectedRole else { return false }

    let hasValidFirstName = !trimmedFirstName.isEmpty
    let hasValidLastName = !trimmedLastName.isEmpty
    let hasValidEmail = !email.trimmingCharacters(in: .whitespaces).isEmpty
    let hasValidPassword = !password.isEmpty
    let passwordsMatch = password == confirmPassword
    let termsChecked = termsAccepted
    let passwordStrengthValid = formValidator.validatePasswordStrength(password).isValid
    // DOB is only required for players (COPPA); parents don't provide their own DOB at signup.
    let hasValidDOB = role == .player
      ? dobString.map { !COPPAHelper.isUnderAge($0) } ?? false
      : true
    // Grad year + primary sport are required for players, same as DOB — mirrors web's
    // onboardingStep1 guard (both must be present, gender/zip stay optional).
    let hasValidPlayerDetails = role == .player
      ? graduationYear != nil && !primarySport.isEmpty
      : true
    let noFieldErrors = fieldErrors.isEmpty

    let familyCodeValid = if role.requiresFamilyCode {
      familyCode.trimmingCharacters(in: .whitespaces).isEmpty ||
        formValidator.validateFamilyCode(familyCode) == nil
    } else {
      true
    }

    // Guardian email is optional (parity with web's guardian-optional signup
    // wizard) — a blank value is valid and simply omits guardian_claims
    // creation server-side. Only a non-blank value is checked for format and
    // distinctness from the player's own email.
    let trimmedGuardianEmail = guardianEmail.trimmingCharacters(in: .whitespaces)
    let guardianEmailValid = isMinorSignup && !trimmedGuardianEmail.isEmpty
      ? formValidator.validateEmail(guardianEmail) == nil &&
        trimmedGuardianEmail.lowercased() != email.trimmingCharacters(in: .whitespaces).lowercased()
      : true

    return hasValidFirstName &&
      hasValidLastName &&
      hasValidEmail &&
      hasValidPassword &&
      passwordsMatch &&
      termsChecked &&
      passwordStrengthValid &&
      hasValidDOB &&
      hasValidPlayerDetails &&
      familyCodeValid &&
      guardianEmailValid &&
      noFieldErrors
  }

  private var trimmedZipCode: String {
    zipCode.trimmingCharacters(in: .whitespaces)
  }

  /// True when both grad year and sport are drafted — the point at which signup should
  /// carry the `pending_*` onboarding-step-1 metadata (mirrors web's `onboardingStep1` guard).
  var hasDraftedOnboardingStep1: Bool {
    graduationYear != nil && !primarySport.isEmpty
  }

  /// Silently auto-derived gender for sports with an unambiguous NCAA classification
  /// (e.g. Baseball → male). `nil` for neutral sports, where the user's own selection is used.
  var derivedGender: String? {
    SportGenderMap.gender(for: primarySport).genderRawValue
  }

  /// Values threaded into `EmailVerificationView` to personalize the waiting copy.
  var draftedPrimarySport: String? { hasDraftedOnboardingStep1 ? primarySport : nil }
  var draftedGraduationYear: Int? { hasDraftedOnboardingStep1 ? graduationYear : nil }

  var isButtonDisabled: Bool {
    isLoading
  }

  /// What "Create account" still needs, in web's words (`continueBlocker` in SignupForm.vue). Skips a field that is
  /// already showing its own error. Nil when the form can be submitted.
  var submitBlocker: String? {
    guard let role = selectedRole, !isFormValid else { return nil }
    let isPlayer = role == .player
    let fields: [(key: FormFieldKey, missing: String?)] = [
      (.firstName, trimmedFirstName.isEmpty ? "first name" : nil),
      (.lastName, trimmedLastName.isEmpty ? "last name" : nil),
      (.email, email.trimmingCharacters(in: .whitespaces).isEmpty ? "email" : nil),
      (.dateOfBirth, isPlayer && dateOfBirth == nil ? "date of birth" : nil),
      (.primarySport, isPlayer && primarySport.isEmpty ? "primary sport" : nil),
      (.graduationYear, isPlayer && graduationYear == nil ? "graduation year" : nil),
      (.password, password.isEmpty ? "password" : nil)
    ]
    let missing = fields.compactMap { fieldErrors[$0.key] == nil ? $0.missing : nil }
    if !missing.isEmpty {
      return "Enter your \(missing.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))) to continue"
    }
    if fieldErrors[.confirmPassword] == nil {
      if confirmPassword.isEmpty { return "Confirm your password to continue" }
      if password != confirmPassword { return "Passwords don't match" }
    }
    if fieldErrors.isEmpty, !termsAccepted { return "Agree to the terms to continue" }
    return "Fix the errors above to continue"
  }

  /// True when the player is under 13 (COPPA). Players 13+ can sign up independently.
  var isUnderCOPPAAge: Bool {
    selectedRole == .player && (dobString.map { COPPAHelper.isUnderAge($0) } ?? false)
  }

  /// True for a 13-17 player: they self-signup and name a guardian instead of
  /// waiting to be invited by one (parity with web PR #784). 18+ players and
  /// parents are unaffected.
  var isMinorSignup: Bool {
    selectedRole == .player && (dobString.map { COPPAHelper.requiresGuardianInvite($0) } ?? false)
  }

  /// Parents always; players only when the entered DOB makes them 18+ (web #1066).
  var isMarketingOptInVisible: Bool {
    MarketingEligibility.isEligible(role: selectedRole, dateOfBirth: dateOfBirth)
  }

  /// nil (field omitted from the request) unless the user was actually offered the choice.
  private var marketingEmailOptInForSignup: Bool? {
    isMarketingOptInVisible ? marketingOptIn : nil
  }

  init(
    authManager: (any AuthManaging)? = nil,
    guardianService: (any GuardianManaging)? = nil,
    turnstileTokenProvider: (any TurnstileTokenProviding)? = nil
  ) {
    self.authManager = authManager ?? AuthManager.shared
    self.guardianService = guardianService ?? GuardianServiceImpl()
    self.turnstileTokenProvider = turnstileTokenProvider ?? TurnstileTokenProvider.shared
  }

  // MARK: - Two-Step Flow

  func selectRole(_ role: UserRole) {
    selectedRole = role
    withAnimation { showForm = true }
  }

  func backToRoleSelection() {
    withAnimation { showForm = false }
    resetFormState()
  }

  private func resetFormState() {
    firstName = ""
    lastName = ""
    email = ""
    dateOfBirth = nil
    password = ""
    confirmPassword = ""
    familyCode = ""
    termsAccepted = false
    marketingOptIn = false
    graduationYear = nil
    primarySport = ""
    gender = ""
    zipCode = ""
    guardianEmail = ""
    fieldErrors = [:]
    errorMessage = nil
    submitWasBlocked = false
  }

  // MARK: - Validation

  /// While a field shows an error, every edit re-checks it so a fix clears at once.
  private func recheck(_ field: FormFieldKey, _ validator: () -> Void) {
    if fieldErrors[field] != nil { validator() }
  }

  private func validate(_ field: FormFieldKey, using validator: () -> String?) {
    fieldErrors[field] = validator()
  }

  func validateFirstName() { validate(.firstName) { formValidator.validateName(trimmedFirstName) } }
  func validateLastName() { validate(.lastName) { formValidator.validateName(trimmedLastName) } }
  func validateEmail() { validate(.email) { formValidator.validateEmail(email) } }

  func validateDateOfBirth() {
    validate(.dateOfBirth) {
      guard let dobString else { return "Enter your date of birth" }
      if COPPAHelper.isUnderAge(dobString) {
        return "You must be 13 or older to create an account"
      }
      return nil
    }
    // isMinorSignup depends on dateOfBirth, so a DOB edit can hide the guardian-email
    // field. Re-validate it so a stale error from a prior minor DOB doesn't keep
    // blocking submit once the field is hidden and can no longer be re-validated by blur.
    validateGuardianEmail()
  }

  func validatePassword() {
    validate(.password) {
      formValidator.validatePasswordStrength(password).isValid
        ? nil
        : "Password does not meet strength requirements"
    }
  }

  func validateConfirmPassword() {
    validate(.confirmPassword) { formValidator.validatePasswordMatch(password, confirmPassword) }
  }

  func validateFamilyCode() {
    guard let role = selectedRole, role.requiresFamilyCode else {
      fieldErrors[.familyCode] = nil
      return
    }
    validate(.familyCode) { formValidator.validateFamilyCode(familyCode) }
  }

  /// Zip is optional; when present it must be 5 numeric digits. Mirrors the same rule
  /// `OnboardingV2ViewModel.saveStep1()` already enforces for the same field.
  func validateZipCode() {
    validate(.zipCode) {
      guard !trimmedZipCode.isEmpty else { return nil }
      guard trimmedZipCode.count == 5, trimmedZipCode.allSatisfy(\.isNumber) else {
        return "Enter a valid 5-digit zip code"
      }
      return nil
    }
  }

  func validateGuardianEmail() {
    let trimmed = guardianEmail.trimmingCharacters(in: .whitespaces)
    guard isMinorSignup, !trimmed.isEmpty else {
      fieldErrors[.guardianEmail] = nil
      return
    }
    validate(.guardianEmail) {
      if let error = formValidator.validateEmail(guardianEmail) { return error }
      if trimmed.lowercased() == email.trimmingCharacters(in: .whitespaces).lowercased() {
        return "Your parent or guardian needs a different email than yours"
      }
      return nil
    }
  }

  func errorBinding(for key: FormFieldKey) -> Binding<String?> {
    Binding(
      get: { self.fieldErrors[key] },
      set: { self.fieldErrors[key] = $0 }
    )
  }

  // MARK: - Actions

  func signup() async {
    guard !isLoading else { return }
    guard let role = selectedRole else {
      errorMessage = "Please select a role"
      return
    }
    isLoading = true
    errorMessage = nil
    defer { isLoading = false }

    validateFirstName()
    validateLastName()
    validateEmail()
    if selectedRole == .player { validateDateOfBirth() }
    validatePassword()
    validateConfirmPassword()
    validateFamilyCode()
    validateZipCode()
    validateGuardianEmail()

    submitWasBlocked = !isFormValid
    guard isFormValid else { return }

    if isMinorSignup, let dobString {
      await signupMinor(dateOfBirth: dobString)
      return
    }

    do {
      let captchaToken = try await turnstileTokenProvider.getToken()
      // Only draft onboarding-step-1 metadata when both grad year and sport are present,
      // mirroring web's `onboardingStep1` guard (gender/zip alone are not enough).
      let draftsStep1 = role == .player && hasDraftedOnboardingStep1
      try await authManager.signup(
        email: email,
        password: password,
        fullName: fullName,
        role: role,
        familyCode: nil,
        dateOfBirth: role == .player ? dobString : nil,
        graduationYear: draftsStep1 ? graduationYear : nil,
        primarySport: draftsStep1 ? primarySport : nil,
        gender: draftsStep1 ? (derivedGender ?? (gender.isEmpty ? nil : gender)) : nil,
        zipCode: draftsStep1 && !trimmedZipCode.isEmpty ? trimmedZipCode : nil,
        captchaToken: captchaToken,
        skipVerificationEmail: false,
        marketingEmailOptIn: marketingEmailOptInForSignup,
        beforePublish: nil
      )

      // No client-side family creation: the server creates it atomically with the account (web#1302), and
      // the family-required gate covers anyone left without one.
      // Only show email verification when no session (e.g. confirmation required)
      if !authManager.isAuthenticated {
        shouldNavigateToVerifyEmail = true
      }
    } catch {
      errorMessage = mapAuthError(error, fallback: Self.createAccountFailed).userMessage
    }
  }

  private static let createAccountFailed = "Couldn't create your account. Check your connection and try again."

  /// Standalone signup for a 13-17 player who names a guardian, via the
  /// dedicated `signup-minor` endpoint (parity with web PR #784). No family
  /// is created client-side: the server creates it at signup with the player
  /// as owner, and the guardian's later confirmation joins into it (web#1302).
  /// The account itself IS auto-confirmed
  /// and sessioned immediately though (parity with the adult path, #167) —
  /// establishSession(fromTokenHash:) below lands the player on the
  /// dashboard, where GuardianPendingBanner/EmailVerificationBanner show.
  private func signupMinor(dateOfBirth: String) async {
    do {
      let captchaToken = try await turnstileTokenProvider.getToken()
      // Same onboarding-step-1 guard as the ordinary signup path: both grad
      // year and sport must be present together, or neither is sent.
      let draftsStep1 = hasDraftedOnboardingStep1
      let trimmedGuardianEmail = guardianEmail.trimmingCharacters(in: .whitespaces)
      let result = try await guardianService.signupMinor(
        email: email,
        password: password,
        firstName: trimmedFirstName,
        lastName: trimmedLastName,
        dateOfBirth: dateOfBirth,
        guardianEmail: trimmedGuardianEmail.isEmpty ? nil : trimmedGuardianEmail,
        captchaToken: captchaToken,
        graduationYear: draftsStep1 ? graduationYear : nil,
        primarySport: draftsStep1 ? primarySport : nil,
        gender: draftsStep1 ? (derivedGender ?? (gender.isEmpty ? nil : gender)) : nil,
        zipCode: draftsStep1 && !trimmedZipCode.isEmpty ? trimmedZipCode : nil
      )
      // The account exists from here on, even if the session step below fails. Deferred so the event
      // lands after establishSession/login identify the user instead of on the anonymous ID.
      defer { OnboardingAnalytics.signupCompleted(role: .player) }
      if let tokenHash = result.tokenHash {
        try await authManager.establishSession(fromTokenHash: tokenHash)
      } else {
        // Fallback for the rare case the server couldn't mint a tokenHash — the
        // captchaToken above was already consumed by signup-minor's own check,
        // so a fresh one is needed here. Mirrors #167's adult-signup fallback.
        let freshCaptchaToken = try await turnstileTokenProvider.getToken()
        try await authManager.login(email: email, password: password, captchaToken: freshCaptchaToken, beforePublish: nil)
      }
    } catch {
      errorMessage = (error as? GuardianServiceError)?
        .message(fallback: "Couldn't create the account. Check your connection and try again.")
        ?? mapAuthError(error, fallback: Self.createAccountFailed).userMessage
    }
  }

  func dismissError() {
    errorMessage = nil
  }

}
