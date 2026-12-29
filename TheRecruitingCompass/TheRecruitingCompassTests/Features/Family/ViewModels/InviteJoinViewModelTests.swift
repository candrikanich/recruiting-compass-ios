import XCTest
@testable import TheRecruitingCompass

@MainActor
final class InviteJoinViewModelTests: XCTestCase {
  nonisolated deinit {}

  var viewModel: InviteJoinViewModel!
  var mockFamilyService: MockFamilyService!
  var mockAuthManager: MockAuthManager!
  var mockTurnstileProvider: MockTurnstileTokenProvider!
  var mockProfileService: MockProfileService!

  override func setUp() {
    mockFamilyService = MockFamilyService()
    mockAuthManager = MockAuthManager()
    mockTurnstileProvider = MockTurnstileTokenProvider()
    mockProfileService = MockProfileService()
    viewModel = InviteJoinViewModel(
      token: "invite-token-1",
      familyService: mockFamilyService,
      authManager: mockAuthManager,
      turnstileTokenProvider: mockTurnstileProvider,
      profileService: mockProfileService
    )
  }

  override func tearDown() {
    viewModel = nil
    mockFamilyService = nil
    mockAuthManager = nil
    mockTurnstileProvider = nil
    mockProfileService = nil
  }

  // MARK: - loadInvite

  func testLoadInvite_success_populatesStateAndLoginEmail() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(email: "invitee@example.com")

    await viewModel.loadInvite()

    XCTAssertEqual(viewModel.inviteDetails?.email, "invitee@example.com")
    XCTAssertEqual(viewModel.loginEmail, "invitee@example.com")
  }

  func testLoadInvite_withPrefill_populatesSignupNames() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(
      prefill: InvitePrefill(firstName: "Alex", lastName: "Rivera")
    )

    await viewModel.loadInvite()

    XCTAssertEqual(viewModel.signupFirstName, "Alex")
    XCTAssertEqual(viewModel.signupLastName, "Rivera")
  }

  func testLoadInvite_inviteError_setsErrorState() async {
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = InviteError.expired

    await viewModel.loadInvite()

    guard case .error(let err) = viewModel.state else {
      return XCTFail("Expected .error state")
    }
    XCTAssertEqual(err, .expired)
  }

  func testLoadInvite_genericError_wrapsAsServerError() async {
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "boom"])

    await viewModel.loadInvite()

    guard case .error(.serverError(let message)) = viewModel.state else {
      return XCTFail("Expected .error(.serverError)")
    }
    XCTAssertEqual(message, "boom")
  }

  // MARK: - accept()

  func testAccept_alreadyAuthenticated_skipsLoginAndAcceptsInvite() async {
    mockAuthManager.isAuthenticated = true

    await viewModel.accept()

    XCTAssertEqual(mockAuthManager.loginCallCount, 0)
    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 1)
    XCTAssertTrue(viewModel.navigateToDashboard)
    XCTAssertEqual(viewModel.successMessage, "You're connected!")
  }

  func testAccept_notAuthenticated_logsInThenAccepts() async {
    mockAuthManager.isAuthenticated = false
    viewModel.loginEmail = "user@example.com"
    viewModel.loginPassword = "password123"

    await viewModel.accept()

    XCTAssertEqual(mockAuthManager.loginCallCount, 1)
    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 1)
    XCTAssertTrue(viewModel.navigateToDashboard)
  }

  func testAccept_authenticated_serverRejection_showsServerMessage() async {
    mockAuthManager.isAuthenticated = true
    let message = "This invitation was sent to a different email address"
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = FamilyError.serverError(message)

    await viewModel.accept()

    XCTAssertEqual(viewModel.errorMessage, message)
    XCTAssertFalse(viewModel.navigateToDashboard)
  }

  func testAccept_login_serverRejection_showsServerMessage() async {
    mockAuthManager.isAuthenticated = false
    viewModel.loginEmail = "user@example.com"
    viewModel.loginPassword = "password123"
    let message = "This invitation has expired"
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = FamilyError.serverError(message)

    await viewModel.accept()

    XCTAssertEqual(viewModel.errorMessage, message)
    XCTAssertFalse(mockAuthManager.isAuthenticated)
  }

  func testAccept_loginFails_setsErrorMessage_doesNotAcceptInvite() async {
    mockAuthManager.isAuthenticated = false
    mockAuthManager.shouldThrowLoginError = true

    await viewModel.accept()

    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 0)
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertFalse(viewModel.navigateToDashboard)
  }

  // Regression: acceptInvite must run BEFORE authManager publishes isAuthenticated, so the
  // onboarding gate's fetch (triggered the instant isAuthenticated flips true) never races the
  // server's hydrateAthleteFromPendingDetails() write.
  func testAccept_notAuthenticated_acceptsInviteBeforeAuthPublishes() async {
    mockAuthManager.isAuthenticated = false
    viewModel.loginEmail = "user@example.com"
    viewModel.loginPassword = "password123"
    var isAuthenticatedDuringAccept: Bool?
    mockFamilyService.onAcceptInvite = { [weak mockAuthManager] in
      isAuthenticatedDuringAccept = mockAuthManager?.isAuthenticated
    }

    await viewModel.accept()

    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 1)
    XCTAssertEqual(isAuthenticatedDuringAccept, false, "acceptInvite must run before isAuthenticated publishes")
    XCTAssertTrue(mockAuthManager.isAuthenticated, "isAuthenticated should still publish true after a successful accept")
    XCTAssertTrue(viewModel.navigateToDashboard)
  }

  func testAccept_notAuthenticated_acceptInviteFails_setsErrorMessage_doesNotPublishSuccess() async {
    mockAuthManager.isAuthenticated = false
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = InviteError.alreadyAccepted

    await viewModel.accept()

    XCTAssertEqual(viewModel.errorMessage, InviteError.alreadyAccepted.errorDescription)
    XCTAssertFalse(viewModel.navigateToDashboard)
    // Regression: a failed acceptInvite must abort login() entirely — isAuthenticated must never
    // publish true for an invite that didn't actually get accepted, or the onboarding gate would
    // load an unhydrated preferences row for a user who isn't really connected to the family.
    XCTAssertFalse(mockAuthManager.isAuthenticated, "login must not publish isAuthenticated when the beforePublish hook throws")
  }

  func testAccept_acceptInviteFails_setsErrorMessage() async {
    mockAuthManager.isAuthenticated = true
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = InviteError.alreadyAccepted

    await viewModel.accept()

    XCTAssertEqual(viewModel.errorMessage, InviteError.alreadyAccepted.errorDescription)
    XCTAssertFalse(viewModel.navigateToDashboard)
  }

  // MARK: - signupAndConnect() validation

  func testSignupAndConnect_noInviteDetails_isNoOp() async {
    await viewModel.signupAndConnect()
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testSignupAndConnect_emptyName_setsError() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails()
    await viewModel.loadInvite()
    viewModel.signupFirstName = ""
    viewModel.signupLastName = "Rivera"

    await viewModel.signupAndConnect()

    XCTAssertEqual(viewModel.signupError, "Please enter your first and last name")
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testSignupAndConnect_playerUnderage_setsError() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "player")
    await viewModel.loadInvite()
    viewModel.signupFirstName = "Alex"
    viewModel.signupLastName = "Rivera"
    viewModel.signupDateOfBirth = Calendar.current.date(byAdding: .year, value: -10, to: .now) ?? .now

    await viewModel.signupAndConnect()

    XCTAssertEqual(viewModel.signupError, "Athletes must be 13 or older")
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testSignupAndConnect_playerWithNoDateChosen_isAskedForIt() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "player")
    await viewModel.loadInvite()
    XCTAssertNil(viewModel.signupDateOfBirth, "an assumed 18th birthday would skip a minor's protections")
    setValidSignupFields()
    viewModel.signupDateOfBirth = nil

    await viewModel.signupAndConnect()

    XCTAssertEqual(viewModel.signupError, "Enter your date of birth")
    XCTAssertEqual(mockAuthManager.signupCallCount, 0)
  }

  func testSignupAndConnect_parentWithNoDate_isNotAskedForIt() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "parent")
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupDateOfBirth = nil

    await viewModel.signupAndConnect()

    XCTAssertNil(viewModel.signupError)
    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
  }

  func testSignupAndConnect_passwordMismatch_setsError() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails()
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupPassword = "password123"
    viewModel.signupConfirmPassword = "different123"

    await viewModel.signupAndConnect()

    XCTAssertEqual(viewModel.signupError, "Passwords don't match")
  }

  func testSignupAndConnect_shortPassword_setsError() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails()
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupPassword = "short"
    viewModel.signupConfirmPassword = "short"

    await viewModel.signupAndConnect()

    XCTAssertEqual(viewModel.signupError, "Password must be at least 8 characters")
  }

  func testSignupAndConnect_doesNotAgreeToTerms_setsError() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails()
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupAgreeToTerms = false

    await viewModel.signupAndConnect()

    XCTAssertEqual(viewModel.signupError, "Please agree to the Terms and Privacy Policy")
  }

  func testSignupAndConnect_success_signsUpAndAcceptsInvite() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(email: "invitee@example.com", role: "parent")
    await viewModel.loadInvite()
    setValidSignupFields()

    await viewModel.signupAndConnect()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 1)
    XCTAssertTrue(viewModel.navigateToDashboard)
    XCTAssertNil(viewModel.signupError)
  }

  // Athlete PII (sport/gradYear/position) is never present in InviteDetails.prefill — the
  // unauthenticated invite-preview lookup deliberately withholds it (see loadInvite's
  // emailExists comment). It's hydrated server-side by the accept endpoint instead
  // (hydrateAthleteFromPendingDetails), which is why signupAndConnect no longer reads
  // invite.prefill at all: accepting the invite (not passing prefill data through signup)
  // is what makes that hydration happen before the onboarding gate can observe an empty sport.
  func testSignupAndConnect_playerRole_doesNotPassPrefillIntoSignup() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "player")
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now

    await viewModel.signupAndConnect()

    XCTAssertNil(mockAuthManager.capturedSignupPrimarySport)
    XCTAssertNil(mockAuthManager.capturedSignupGraduationYear)
    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 1)
    XCTAssertEqual(viewModel.successMessage, "You're connected!")
  }

  // accept.post.ts stamps email_verified_at the moment the invite is accepted (moments
  // after this signup call returns), so an invite signup must never trigger the
  // verify-email flow — regression test for the bug where invited players received a
  // "verify your email" email despite acceptance auto-verifying them.
  func testSignupAndConnect_passesSkipVerificationEmailTrue() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "player")
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now

    await viewModel.signupAndConnect()

    XCTAssertEqual(mockAuthManager.capturedSignupSkipVerificationEmail, true)
  }

  // The account exists the moment signup succeeds, so a rejected accept must leave the user
  // signed in (retry via the authenticated Connect button, or Close) instead of reporting
  // "Could not create account" and stranding them on a duplicate-account error.
  func testSignupAndConnect_acceptInviteFails_keepsUserSignedInWithServerMessage() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "player")
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now
    let message = "This family already has a player"
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = FamilyError.serverError(message)

    await viewModel.signupAndConnect()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertTrue(mockAuthManager.isAuthenticated)
    XCTAssertEqual(viewModel.errorMessage, message)
    XCTAssertNil(viewModel.signupError)
    XCTAssertFalse(viewModel.navigateToDashboard)
    XCTAssertFalse(viewModel.showBirthdayConfirmStep)
  }

  func testSignupAndConnect_acceptInviteFails_thenRetryAcceptSucceeds() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "parent")
    await viewModel.loadInvite()
    setValidSignupFields()
    mockFamilyService.shouldSucceed = false
    await viewModel.signupAndConnect()

    mockFamilyService.shouldSucceed = true
    await viewModel.accept()

    XCTAssertEqual(mockAuthManager.signupCallCount, 1)
    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 2)
    XCTAssertNil(viewModel.errorMessage)
    XCTAssertTrue(viewModel.navigateToDashboard)
  }

  func testSignupAndConnect_signupFails_setsSignupError() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails()
    await viewModel.loadInvite()
    setValidSignupFields()
    mockAuthManager.shouldThrowSignupError = true

    await viewModel.signupAndConnect()

    XCTAssertNotNil(viewModel.signupError)
    XCTAssertEqual(mockFamilyService.acceptInviteCallCount, 0)
    XCTAssertFalse(viewModel.navigateToDashboard)
  }

  // MARK: - signupAndConnect() birthday confirm step

  func testSignupAndConnect_playerRole_withPrefillDob_showsConfirmStepPrefilled() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "player")
    mockFamilyService.stubbedAcceptInviteResponse = AcceptInviteResponse(
      success: true,
      familyUnitId: "family-1",
      onboardingComplete: true,
      prefill: InvitePrefill(firstName: "Alex", lastName: "Rivera", dateOfBirth: "2010-05-01")
    )
    await viewModel.loadInvite()
    setValidSignupFields()
    viewModel.signupDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now

    await viewModel.signupAndConnect()

    XCTAssertTrue(viewModel.showBirthdayConfirmStep)
    XCTAssertFalse(viewModel.navigateToDashboard)
    XCTAssertTrue(viewModel.dateOfBirthWasPrefilled)

    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    XCTAssertEqual(formatter.string(from: viewModel.confirmedDateOfBirth), "2010-05-01")
  }

  func testSignupAndConnect_playerRole_withoutPrefillDob_fallsBackToSignupValue() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "player")
    mockFamilyService.stubbedAcceptInviteResponse = AcceptInviteResponse(
      success: true,
      familyUnitId: "family-1",
      onboardingComplete: true,
      prefill: nil
    )
    await viewModel.loadInvite()
    setValidSignupFields()
    let signupDob = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now
    viewModel.signupDateOfBirth = signupDob

    await viewModel.signupAndConnect()

    XCTAssertTrue(viewModel.showBirthdayConfirmStep)
    XCTAssertFalse(viewModel.dateOfBirthWasPrefilled)
    XCTAssertEqual(
      Calendar.current.startOfDay(for: viewModel.confirmedDateOfBirth),
      Calendar.current.startOfDay(for: signupDob)
    )
  }

  func testSignupAndConnect_parentRole_neverShowsConfirmStep() async {
    mockFamilyService.stubbedInviteDetails = makeInviteDetails(role: "parent")
    await viewModel.loadInvite()
    setValidSignupFields()

    await viewModel.signupAndConnect()

    XCTAssertFalse(viewModel.showBirthdayConfirmStep)
    XCTAssertTrue(viewModel.navigateToDashboard)
  }

  // MARK: - confirmBirthday()

  func testConfirmBirthday_success_persistsAndNavigates() async {
    viewModel.signupFirstName = "Alex"
    viewModel.signupLastName = "Rivera"
    viewModel.confirmedDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now

    await viewModel.confirmBirthday()

    XCTAssertEqual(mockProfileService.updatePersonalInfoCallCount, 1)
    XCTAssertEqual(mockProfileService.lastFullName, "Alex Rivera")
    XCTAssertFalse(viewModel.showBirthdayConfirmStep)
    XCTAssertTrue(viewModel.navigateToDashboard)
    XCTAssertNil(viewModel.birthdayConfirmError)
  }

  func testConfirmBirthday_underage_setsErrorAndDoesNotNavigate() async {
    viewModel.confirmedDateOfBirth = Calendar.current.date(byAdding: .year, value: -10, to: .now) ?? .now

    await viewModel.confirmBirthday()

    XCTAssertEqual(mockProfileService.updatePersonalInfoCallCount, 0)
    XCTAssertNotNil(viewModel.birthdayConfirmError)
    XCTAssertFalse(viewModel.navigateToDashboard)
  }

  func testConfirmBirthday_profileServiceThrows_stillNavigates() async {
    mockProfileService.shouldThrowOnUpdatePersonalInfo = true
    viewModel.confirmedDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now

    await viewModel.confirmBirthday()

    XCTAssertEqual(mockProfileService.updatePersonalInfoCallCount, 1)
    XCTAssertFalse(viewModel.showBirthdayConfirmStep)
    XCTAssertTrue(viewModel.navigateToDashboard, "a DOB PATCH failure must fail open, not strand the player")
    XCTAssertTrue(viewModel.showBirthdaySaveFailedToast, "player must be told the edit didn't save")
    XCTAssertNotNil(viewModel.birthdaySaveFailedMessage)
  }

  // MARK: - decline()

  func testDecline_success_setsDeclinedState() async {
    await viewModel.decline()

    XCTAssertEqual(mockFamilyService.declineInviteCallCount, 1)
    XCTAssertEqual(viewModel.state, .declined)
  }

  func testDecline_failure_setsErrorMessage() async {
    mockFamilyService.shouldSucceed = false

    await viewModel.decline()

    XCTAssertEqual(viewModel.errorMessage, "Couldn't decline the invite. Check your connection and try again.")
    XCTAssertNotEqual(viewModel.state, .declined)
  }

  // MARK: - Helpers

  private func setValidSignupFields() {
    viewModel.signupFirstName = "Alex"
    viewModel.signupLastName = "Rivera"
    viewModel.signupDateOfBirth = Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now
    viewModel.signupPassword = "password123"
    viewModel.signupConfirmPassword = "password123"
    viewModel.signupAgreeToTerms = true
  }

  private func makeInviteDetails(
    email: String = "invitee@example.com",
    role: String = "parent",
    prefill: InvitePrefill? = nil,
    emailExists: Bool = false
  ) -> InviteDetails {
    InviteDetails(
      invitationId: "inv-1",
      email: email,
      role: role,
      familyName: "Test Family",
      inviterName: "Test Inviter",
      emailExists: emailExists,
      prefill: prefill
    )
  }
}

// #151 review: the server always sends emailExists=false (no account-existence
// disclosure pre-acceptance), so an existing invitee must have a manual way to
// reach the login form instead of being stuck on signup.
extension InviteJoinViewModelTests {
  func testShowsLoginSection_defaultsToServerHint_whenNoOverride() {
    XCTAssertFalse(viewModel.showsLoginSection(for: makeInviteDetails(emailExists: false)))
    XCTAssertTrue(viewModel.showsLoginSection(for: makeInviteDetails(emailExists: true)))
  }

  func testShowsLoginSection_manualOverrideWinsOverServerHint() {
    viewModel.authModeOverride = true
    XCTAssertTrue(viewModel.showsLoginSection(for: makeInviteDetails(emailExists: false)))

    viewModel.authModeOverride = false
    XCTAssertFalse(viewModel.showsLoginSection(for: makeInviteDetails(emailExists: true)))
  }
}
