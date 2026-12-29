import XCTest
@testable import TheRecruitingCompass

@MainActor
final class SignupViewModelTests: XCTestCase {
  nonisolated deinit {}
  var sut: SignupViewModel!
  var mockAuthManager: MockAuthManager!
  var mockGuardianService: MockGuardianService!
  var mockTurnstileProvider: MockTurnstileTokenProvider!

  @MainActor
  override func setUp() {
    super.setUp()
    mockAuthManager = MockAuthManager()
    mockGuardianService = MockGuardianService()
    mockTurnstileProvider = MockTurnstileTokenProvider()
    sut = SignupViewModel(
      authManager: mockAuthManager,
      guardianService: mockGuardianService,
      turnstileTokenProvider: mockTurnstileProvider
    )
  }

  override func tearDown() {
    sut = nil
    mockAuthManager = nil
    mockGuardianService = nil
    mockTurnstileProvider = nil
    super.tearDown()
  }

  // MARK: - Helpers

  private func fillValidForm(role: UserRole = .parent) {
    sut.selectRole(role)
    sut.firstName = "John"
    sut.lastName = "Doe"
    sut.email = "john@example.com"
    sut.password = "StrongPass123"
    sut.confirmPassword = "StrongPass123"
    sut.termsAccepted = true
    // An unambiguous adult. Tests that exercise minor/adult routing set dateOfBirth explicitly.
    if role == .player {
      sut.graduationYear = 2028
      sut.primarySport = "Soccer"
      sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -20, to: .now)!
    }
  }

  // MARK: - Initialization Tests

  func testInitialState() {
    XCTAssertNil(sut.selectedRole)
    XCTAssertFalse(sut.showForm)
    XCTAssertEqual(sut.firstName, "")
    XCTAssertEqual(sut.lastName, "")
    XCTAssertEqual(sut.email, "")
    XCTAssertEqual(sut.password, "")
    XCTAssertEqual(sut.confirmPassword, "")
    XCTAssertEqual(sut.familyCode, "")
    XCTAssertFalse(sut.termsAccepted)
    XCTAssertFalse(sut.isLoading)
    XCTAssertNil(sut.errorMessage)
    XCTAssertTrue(sut.fieldErrors.isEmpty)
  }

  // MARK: - Date of birth starts unset (ios#277)

  func testPlayer_untouchedDateOfBirth_isNotAMinorAndCannotSubmit() async {
    fillValidForm(role: .player)
    sut.dateOfBirth = nil

    XCTAssertFalse(sut.isFormValid)
    XCTAssertFalse(sut.isMinorSignup, "no date is not evidence of a minor")
    XCTAssertFalse(sut.isUnderCOPPAAge)

    await sut.signup()

    XCTAssertEqual(sut.fieldErrors[.dateOfBirth], "Enter your date of birth")
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
    XCTAssertEqual(mockGuardianService.signupMinorCallCount, 0)
  }

  func testDateOfBirth_startsUnsetAndClearsOnBackToRoleSelection() {
    XCTAssertNil(sut.dateOfBirth)
    fillValidForm(role: .player)
    sut.backToRoleSelection()
    XCTAssertNil(sut.dateOfBirth)
  }

  func testSubmitBlocker_namesTheMissingDateOfBirth() {
    fillValidForm(role: .player)
    XCTAssertNil(sut.submitBlocker)
    sut.dateOfBirth = nil
    XCTAssertEqual(sut.submitBlocker, "Enter your date of birth to continue")
    sut.primarySport = ""
    sut.graduationYear = nil
    XCTAssertEqual(
      sut.submitBlocker, "Enter your date of birth, primary sport, and graduation year to continue")
  }

  func testSubmitBlocker_afterEveryFieldIsFilled() {
    fillValidForm(role: .parent)
    sut.termsAccepted = false
    XCTAssertEqual(sut.submitBlocker, "Agree to the terms to continue")
    sut.confirmPassword = "Different123"
    XCTAssertEqual(sut.submitBlocker, "Passwords don't match")
    sut.confirmPassword = ""
    XCTAssertEqual(sut.submitBlocker, "Confirm your password to continue")
  }

  func testSubmitBlocker_underThirteen_pointsAtTheFieldError() {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -10, to: .now)
    sut.validateDateOfBirth()
    XCTAssertEqual(sut.submitBlocker, "Fix the errors above to continue")
  }

  func testParent_needsNoDateOfBirth() {
    fillValidForm(role: .parent)
    XCTAssertNil(sut.dateOfBirth)
    XCTAssertTrue(sut.isFormValid)
  }

  // MARK: - Two-Step Flow Tests

  func testSelectRoleSetsRoleAndShowsForm() {
    sut.selectRole(.parent)

    XCTAssertEqual(sut.selectedRole, .parent)
    XCTAssertTrue(sut.showForm)
  }

  func testBackToRoleSelectionResetsState() {
    sut.selectRole(.player)
    sut.firstName = "John"
    sut.lastName = "Doe"
    sut.email = "john@example.com"
    sut.password = "StrongPass123"
    sut.familyCode = "FAM-ABC123"

    sut.backToRoleSelection()

    XCTAssertFalse(sut.showForm)
    XCTAssertEqual(sut.firstName, "")
    XCTAssertEqual(sut.lastName, "")
    XCTAssertEqual(sut.email, "")
    XCTAssertEqual(sut.password, "")
    XCTAssertEqual(sut.confirmPassword, "")
    XCTAssertEqual(sut.familyCode, "")
    XCTAssertFalse(sut.termsAccepted)
    XCTAssertTrue(sut.fieldErrors.isEmpty)
  }

  // MARK: - Validation Tests
  func testValidateFirstName() {
    sut.firstName = "John"
    sut.validateFirstName()

    XCTAssertNil(sut.fieldErrors[.firstName])
  }

  func testValidateFirstNameWithError() {
    sut.firstName = "J"
    sut.validateFirstName()

    XCTAssertNotNil(sut.fieldErrors[.firstName])
  }

  func testValidateLastName() {
    sut.lastName = "Doe"
    sut.validateLastName()

    XCTAssertNil(sut.fieldErrors[.lastName])
  }

  func testValidateLastNameWithError() {
    sut.lastName = "D"
    sut.validateLastName()

    XCTAssertNotNil(sut.fieldErrors[.lastName])
  }

  func testValidateEmail() {
    sut.email = "john@example.com"
    sut.validateEmail()

    XCTAssertNil(sut.fieldErrors[.email])
  }

  func testValidateEmailWithError() {
    sut.email = "invalid.email"
    sut.validateEmail()

    XCTAssertNotNil(sut.fieldErrors[.email])
  }

  func testValidatePassword() {
    sut.password = "StrongPass123"
    sut.validatePassword()

    XCTAssertNil(sut.fieldErrors[.password])
  }

  func testValidatePasswordWithWeakPassword() {
    sut.password = "weak"
    sut.validatePassword()

    XCTAssertNotNil(sut.fieldErrors[.password])
  }

  func testValidateConfirmPassword() {
    sut.password = "StrongPass123"
    sut.confirmPassword = "StrongPass123"
    sut.validateConfirmPassword()

    XCTAssertNil(sut.fieldErrors[.confirmPassword])
  }

  func testValidateConfirmPasswordMismatch() {
    sut.password = "StrongPass123"
    sut.confirmPassword = "DifferentPass123"
    sut.validateConfirmPassword()

    XCTAssertNotNil(sut.fieldErrors[.confirmPassword])
  }

  func testValidateFamilyCodeForParentRole() {
    sut.selectedRole = .parent
    sut.familyCode = "FAM-ABC123"
    sut.validateFamilyCode()

    XCTAssertNil(sut.fieldErrors[.familyCode])
  }

  func testValidateFamilyCodeOptionalForParentRole() {
    sut.selectedRole = .parent
    sut.familyCode = ""
    sut.validateFamilyCode()

    XCTAssertNil(sut.fieldErrors[.familyCode])
  }

  func testValidateFamilyCodeNotRequiredForPlayerRole() {
    sut.selectedRole = .player
    sut.familyCode = ""
    sut.validateFamilyCode()

    XCTAssertNil(sut.fieldErrors[.familyCode])
  }

  // MARK: - Submitting an incomplete form (ios#600)

  func testSubmittingWithOnlyTermsMissing_namesThemWithoutABanner() async {
    fillValidForm(role: .parent)
    sut.termsAccepted = false

    await sut.signup()

    XCTAssertTrue(sut.submitWasBlocked)
    XCTAssertEqual(sut.submitBlocker, "Agree to the terms to continue")
    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testCompletingTheFormAfterABlockedSubmit_signsUp() async {
    fillValidForm(role: .parent)
    sut.termsAccepted = false
    await sut.signup()
    sut.termsAccepted = true

    await sut.signup()

    XCTAssertFalse(sut.submitWasBlocked)
    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
  }

  func testFixingEachFieldClearsItsErrorWhileTyping() async {
    fillValidForm(role: .parent)
    sut.firstName = ""
    sut.lastName = ""
    sut.email = "abc"
    sut.password = "weak"
    XCTAssertTrue(sut.fieldErrors.isEmpty, "No error before the first check")
    await sut.signup()
    let order: [FormFieldKey] = [.firstName, .lastName, .email, .password, .confirmPassword]
    XCTAssertEqual(Set(sut.fieldErrors.keys), Set(order))
    XCTAssertEqual(sut.fieldErrors.firstInvalid(in: order), .firstName)

    sut.firstName = "John"
    XCTAssertEqual(sut.fieldErrors.firstInvalid(in: order), .lastName)
    sut.lastName = "Doe"
    sut.email = "john@example.com"
    sut.password = sut.confirmPassword

    XCTAssertTrue(sut.fieldErrors.isEmpty, "The matching confirmation clears with the password")
    XCTAssertTrue(sut.isFormValid)
  }

  func testChangingYourOwnEmailClearsAGuardianEmailClash() {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)
    sut.guardianEmail = sut.email
    sut.validateGuardianEmail()
    XCTAssertNotNil(sut.fieldErrors[.guardianEmail])
    sut.email = "someone.else@example.com"
    XCTAssertNil(sut.fieldErrors[.guardianEmail])
  }

  // MARK: - Form Validity Tests

  func testIsFormValidForParentRole() {
    fillValidForm(role: .parent)

    XCTAssertTrue(sut.isFormValid)
  }

  func testIsFormValidForParentRoleWithoutFamilyCode() {
    fillValidForm(role: .parent)
    sut.familyCode = ""

    XCTAssertTrue(sut.isFormValid)
  }

  func testIsFormValidForParentRoleWithFamilyCode() {
    fillValidForm(role: .parent)
    sut.familyCode = "FAM-ABC123"

    XCTAssertTrue(sut.isFormValid)
  }

  func testIsFormValidForPlayerRoleWithoutFamilyCode() {
    fillValidForm(role: .player)
    sut.familyCode = ""

    XCTAssertTrue(sut.isFormValid)
  }

  func testFormValidForMinorPlayer13to17WithoutGuardianEmail() {
    // Players 13-17 self-signup; naming a guardian is optional (parity with
    // web's guardian-optional pivot, migration
    // 20260927000000_guardian_link_optional.sql, web PR #784→#790). A player
    // who leaves the field blank can invite a guardian later from the
    // dashboard — the form must not block submission on it.
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!

    XCTAssertFalse(sut.isUnderCOPPAAge)
    XCTAssertTrue(sut.isMinorSignup)
    XCTAssertEqual(sut.guardianEmail, "", "Guardian email starts blank")
    XCTAssertTrue(sut.isFormValid, "A blank guardian email must not block submission")
  }

  func testFormValidForMinorPlayer13to17WithGuardianEmail() {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!

    sut.guardianEmail = "guardian@example.com"
    XCTAssertTrue(sut.isFormValid, "Valid guardian email (different from the player's own) should unblock submission")
  }

  func testFormInvalidForMinorPlayerWhenGuardianEmailMatchesOwnEmail() {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = sut.email

    XCTAssertFalse(sut.isFormValid, "A minor cannot name themselves as their own guardian")
  }

  func testFormValidForAdultPlayer() {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -20, to: .now)!

    XCTAssertFalse(sut.isUnderCOPPAAge)
    XCTAssertTrue(sut.isFormValid)
  }

  func testIsUnderCOPPAAgeFalseForParent() {
    fillValidForm(role: .parent)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!

    XCTAssertFalse(sut.isUnderCOPPAAge, "COPPA age check applies only to the player role")
  }

  func testIsFormInvalidWhenPasswordsDoNotMatch() {
    fillValidForm(role: .parent)
    sut.confirmPassword = "DifferentPass123"

    XCTAssertFalse(sut.isFormValid)
  }

  func testIsFormInvalidWhenTermsNotAccepted() {
    fillValidForm(role: .parent)
    sut.termsAccepted = false

    XCTAssertFalse(sut.isFormValid)
  }

  func testIsFormInvalidWhenNoRoleSelected() {
    sut.selectedRole = nil
    sut.firstName = "John"
    sut.lastName = "Doe"
    sut.email = "john@example.com"
    sut.password = "StrongPass123"
    sut.confirmPassword = "StrongPass123"
    sut.termsAccepted = true

    XCTAssertFalse(sut.isFormValid)
  }

  func testIsFormInvalidWhenFieldErrors() {
    fillValidForm(role: .parent)
    sut.fieldErrors[.email] = "Invalid email"

    XCTAssertFalse(sut.isFormValid)
  }

  // MARK: - isButtonDisabled Tests

  func testButtonStaysEnabledWhenFormInvalid() {
    sut.selectRole(.player)

    XCTAssertFalse(sut.isFormValid)
    XCTAssertFalse(sut.isButtonDisabled)
  }

  func testIsButtonDisabledWhenLoading() {
    fillValidForm()
    sut.isLoading = true

    XCTAssertTrue(sut.isButtonDisabled)
  }

  func testIsButtonEnabledWhenFormValidAndNotLoading() {
    fillValidForm()

    XCTAssertFalse(sut.isButtonDisabled)
  }

  // MARK: - Error Handling Tests

  func testDismissError() {
    sut.errorMessage = "Test error"
    sut.dismissError()

    XCTAssertNil(sut.errorMessage)
  }

  // MARK: - Signup Happy Path Tests

  func testSignupSuccessNavigatesToEmailVerification() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .parent)

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
    XCTAssertNil(sut.errorMessage)
  }

  func testSignupSuccessResetsLoadingState() async {
    fillValidForm(role: .parent)

    await sut.signup()

    XCTAssertFalse(sut.isLoading)
  }

  func testSignupSuccessForPlayerRole() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .player)

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
  }

  // MARK: - Onboarding Step 1 Tests

  func testPlayerRoleRequiresGradYearAndSport() {
    fillValidForm(role: .player)
    sut.graduationYear = nil

    XCTAssertFalse(sut.isFormValid)
  }

  func testParentRoleDoesNotRequireGradYearOrSport() {
    fillValidForm(role: .parent)

    XCTAssertTrue(sut.isFormValid)
  }

  func testSignupSendsOnboardingStep1MetadataWhenBothPresent() async {
    fillValidForm(role: .player)

    await sut.signup()

    XCTAssertEqual(mockAuthManager.capturedSignupGraduationYear, 2028)
    XCTAssertEqual(mockAuthManager.capturedSignupPrimarySport, "Soccer")
  }

  func testSignupOmitsOnboardingStep1MetadataForParentRole() async {
    fillValidForm(role: .parent)

    await sut.signup()

    XCTAssertNil(mockAuthManager.capturedSignupGraduationYear)
    XCTAssertNil(mockAuthManager.capturedSignupPrimarySport)
  }

  func testSignupAutoDerivesGenderForUnambiguousSport() async {
    fillValidForm(role: .player)
    sut.primarySport = "Baseball"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.capturedSignupGender, "male")
  }

  func testSignupUsesUserSelectedGenderForNeutralSport() async {
    fillValidForm(role: .player)
    sut.primarySport = "Soccer"
    sut.gender = "female"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.capturedSignupGender, "female")
  }

  func testSignupSendsZipCodeWhenValid() async {
    fillValidForm(role: .player)
    sut.zipCode = "94105"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.capturedSignupZipCode, "94105")
  }

  func testInvalidZipCodeBlocksSignup() async {
    fillValidForm(role: .player)
    sut.zipCode = "abc"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testValidZipCodeProducesNoFieldError() {
    sut.zipCode = "94105"
    sut.validateZipCode()

    XCTAssertNil(sut.fieldErrors[.zipCode])
  }

  func testEmptyZipCodeIsValidSinceOptional() {
    sut.zipCode = ""
    sut.validateZipCode()

    XCTAssertNil(sut.fieldErrors[.zipCode])
  }

  // MARK: - Guardian-Linked Signup (13-17 players)

  func testSignupRoutesMinorThroughGuardianServiceNotAuthManager() async {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "guardian@example.com"

    await sut.signup()

    XCTAssertEqual(mockGuardianService.signupMinorCallCount, 1)
    XCTAssertEqual(mockGuardianService.capturedSignupMinorEmail, "john@example.com")
    XCTAssertEqual(mockGuardianService.capturedSignupMinorGuardianEmail, "guardian@example.com")
    XCTAssertEqual(mockAuthManager.signupCallCount, 0, "Minor signup must not go through the ordinary authManager.signup path")
    XCTAssertEqual(mockAuthManager.establishSessionCallCount, 1, "A minted tokenHash must establish a session, landing the player on the dashboard")
    XCTAssertEqual(mockAuthManager.capturedTokenHash, "mock-token-hash")
    XCTAssertFalse(sut.shouldNavigateToVerifyEmail)
  }

  // Analytics starts off for under-18s (web#2478).
  func testSignupMinor_stopsAnalyticsBeforeSigningInAndSendsNothing() async {
    let harness = AnalyticsHarness()
    defer { harness.restore() }
    let transport = harness.transport
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "guardian@example.com"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.establishSessionCallCount, 1)
    XCTAssertTrue(Analytics.isOptedOut)
    XCTAssertTrue(transport.events(named: "signup_completed").isEmpty)
    XCTAssertFalse(transport.order.contains("identify"))
  }

  func testSignupMinor_signupCompletedNotFiredWhenGuardianCallThrows() async {
    let harness = AnalyticsHarness()
    defer { harness.restore() }
    let transport = harness.transport
    mockGuardianService.shouldThrowSignupMinorError = true
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "guardian@example.com"

    await sut.signup()

    XCTAssertTrue(transport.events(named: "signup_completed").isEmpty)
  }

  func testSignupMinor_serverWithoutText_namesCreatingTheAccount() async {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "guardian@example.com"
    mockGuardianService.shouldThrowSignupMinorError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(-1, message: nil)

    await sut.signup()

    XCTAssertEqual(sut.errorMessage, "Couldn't create the account. Check your connection and try again.")
  }

  func testSignupMinorSurfacesServerErrorMessage() async {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "guardian@example.com"
    mockGuardianService.shouldThrowSignupMinorError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(400, message: "An account with this email already exists")

    await sut.signup()

    XCTAssertEqual(sut.errorMessage, "An account with this email already exists")
    XCTAssertEqual(mockAuthManager.establishSessionCallCount, 0)
  }

  func testSignupDoesNotRouteAdultPlayerThroughGuardianService() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -20, to: .now)!

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertEqual(mockGuardianService.signupMinorCallCount, 0)
  }

  func testSignupMinorForwardsOnboardingStep1Draft() async {
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "guardian@example.com"

    await sut.signup()

    // fillValidForm already drafts graduationYear/primarySport for role: .player.
    XCTAssertEqual(mockGuardianService.capturedSignupMinorGraduationYear, sut.graduationYear)
    XCTAssertEqual(mockGuardianService.capturedSignupMinorPrimarySport, sut.primarySport)
  }

  func testSignupMinorWithoutGuardianEmailSendsNilNotEmptyString() async {
    // Guardian-optional: a blank field must reach the server as omitted
    // (nil), not as an empty string that would fail the server's own email
    // format validation — see server/api/auth/signup-minor.post.ts.
    //
    // The mocked response also carries guardianEmail: nil here (the real
    // shape of a guardian-free signup's server response) so this test
    // exercises the VM handling that result, not just a fixture that always
    // has an address regardless of what was actually sent.
    mockGuardianService.mockSignupMinorResult = SignupMinorResult(
      ok: true, guardianEmail: nil, guardianEmailSent: false, tokenHash: "mock-token-hash")
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = ""

    await sut.signup()

    XCTAssertEqual(mockGuardianService.signupMinorCallCount, 1)
    XCTAssertNil(mockGuardianService.capturedSignupMinorGuardianEmail)
    XCTAssertEqual(mockAuthManager.establishSessionCallCount, 1, "A successful guardian-free result must still establish a session")
    XCTAssertNil(sut.errorMessage)
  }

  func testValidateGuardianEmailProducesNoErrorWhenBlank() {
    // A blank guardian email is a valid, distinct state from an invalid one
    // (parity with web's guardian-optional signup wizard).
    fillValidForm(role: .player)
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = ""

    sut.validateGuardianEmail()

    XCTAssertNil(sut.fieldErrors[.guardianEmail])
  }

  // MARK: - Signup Validation Guard Tests

  func testSignupWithInvalidFormDoesNotCallAuthManager() async {
    sut.selectRole(.parent)
    sut.firstName = ""
    sut.lastName = ""
    sut.email = ""
    sut.password = ""
    sut.confirmPassword = ""
    sut.termsAccepted = false

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
    XCTAssertFalse(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupWithInvalidFormShowsFieldErrorsOnly() async {
    sut.selectRole(.parent)
    sut.firstName = ""
    sut.lastName = ""
    sut.email = "invalid"
    sut.password = "weak"
    sut.confirmPassword = "different"
    sut.termsAccepted = false

    await sut.signup()

    XCTAssertNil(sut.errorMessage)
    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testSignupWithNoRoleSelectedSetsErrorMessage() async {
    sut.selectedRole = nil
    sut.firstName = "John"
    sut.lastName = "Doe"
    sut.email = "john@example.com"
    sut.password = "StrongPass123"
    sut.confirmPassword = "StrongPass123"
    sut.termsAccepted = true

    await sut.signup()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testSignupWithUnacceptedTermsDoesNotCallAuthManager() async {
    fillValidForm(role: .parent)
    sut.termsAccepted = false

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testSignupRunsAllValidationsBeforeApiCall() async {
    sut.selectRole(.parent)
    sut.firstName = "J"
    sut.lastName = "D"
    sut.email = "bad"
    sut.password = "x"
    sut.confirmPassword = "y"
    sut.termsAccepted = false

    await sut.signup()

    XCTAssertNotNil(sut.fieldErrors[.firstName])
    XCTAssertNotNil(sut.fieldErrors[.lastName])
    XCTAssertNotNil(sut.fieldErrors[.email])
    XCTAssertNotNil(sut.fieldErrors[.password])
    XCTAssertNotNil(sut.fieldErrors[.confirmPassword])
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  // MARK: - Signup Error Handling Tests

  func testSignupWithAuthErrorDisplaysErrorDescription() async {
    fillValidForm(role: .parent)
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .emailAlreadyRegistered

    await sut.signup()

    XCTAssertEqual(sut.errorMessage, "An account with this email already exists")
    XCTAssertFalse(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupWithNetworkErrorDisplaysMessage() async {
    fillValidForm(role: .parent)
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .networkError("No internet connection")

    await sut.signup()

    XCTAssertEqual(sut.errorMessage, "No internet connection")
    XCTAssertFalse(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupWithServerErrorDisplaysMessage() async {
    fillValidForm(role: .parent)
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .serverError("Internal server error")

    await sut.signup()

    XCTAssertEqual(sut.errorMessage, "Couldn't create your account. Check your connection and try again.")
    XCTAssertFalse(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupWithPasswordTooWeakErrorDisplaysMessage() async {
    fillValidForm(role: .parent)
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .passwordTooWeak

    await sut.signup()

    XCTAssertEqual(sut.errorMessage, "Password does not meet strength requirements")
    XCTAssertFalse(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupErrorResetsLoadingState() async {
    fillValidForm(role: .parent)
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .networkError("Timeout")

    await sut.signup()

    XCTAssertFalse(sut.isLoading)
  }

  func testSignupClearsErrorMessageBeforeAttempt() async {
    fillValidForm(role: .parent)
    sut.errorMessage = "Previous error"

    await sut.signup()

    XCTAssertNil(sut.errorMessage)
  }

  // MARK: - Signup Family Code Logic Tests

  func testSignupSendsFamilyCodeForParentRole() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .parent)
    sut.familyCode = "FAM-ABC123"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupSendsNilFamilyCodeForPlayerRole() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .player)
    sut.familyCode = "FAM-SHOULDBEIGNORED"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupSendsNilFamilyCodeWhenEmptyForParentRole() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .parent)
    sut.familyCode = ""

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
  }

  func testSignupTrimsWhitespaceFamilyCode() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .parent)
    sut.familyCode = "   "

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
  }

  // MARK: - Signup Integration / State Transition Tests

  func testSignupRetryAfterErrorDismissal() async {
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .parent)
    mockAuthManager.shouldThrowSignupError = true
    mockAuthManager.mockErrorToThrow = .networkError("Timeout")

    await sut.signup()
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertFalse(sut.shouldNavigateToVerifyEmail)

    sut.dismissError()
    mockAuthManager.shouldThrowSignupError = false

    await sut.signup()
    XCTAssertNil(sut.errorMessage)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
    XCTAssertEqual(mockAuthManager.signupCallCount, 2)
  }

  func testSignupWithInvalidFamilyCodeFormatDoesNotCallAuthManager() async {
    // Neither role requires family code at signup; invalid code is ignored and signup proceeds.
    mockAuthManager.setAuthenticatedAfterSignup = false
    fillValidForm(role: .player)
    sut.familyCode = "INVALID"

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(sut.shouldNavigateToVerifyEmail)
  }

  // MARK: - Captcha Tests

  func testSignupFetchesAndForwardsCaptchaToken() async {
    let mockTurnstile = MockTurnstileTokenProvider()
    mockTurnstile.tokenToReturn = "captcha-signup-456"
    sut = SignupViewModel(authManager: mockAuthManager, turnstileTokenProvider: mockTurnstile)
    fillValidForm()

    await sut.signup()

    XCTAssertEqual(mockTurnstile.getTokenCallCount, 1)
    XCTAssertEqual(mockAuthManager.capturedSignupCaptchaToken, "captcha-signup-456")
  }

  func testSignupSurfacesCaptchaFailure() async {
    let mockTurnstile = MockTurnstileTokenProvider()
    mockTurnstile.shouldThrowError = true
    sut = SignupViewModel(authManager: mockAuthManager, turnstileTokenProvider: mockTurnstile)
    fillValidForm()

    await sut.signup()

    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
    XCTAssertEqual(sut.errorMessage, "Couldn't verify you're human. Try the check again.")
  }
}
