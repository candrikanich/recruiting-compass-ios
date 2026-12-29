import XCTest
@testable import TheRecruitingCompass

/// ios#708: every Family failure path shows the sentence naming its own action when the server sent no text
/// (`FamilyAPIClient` yields `.noServerMessage`) or the transport failed. Each test drives the failure and
/// asserts the exact string shown, so a reworded, concatenated or raw-text fallback cannot slip through.
@MainActor
final class FamilyFailureCopyTests: XCTestCase {
  nonisolated deinit {}

  private static let tryAgain = "Check your connection and try again."

  /// What the API client and transport can hand a view model when no server text is safe to show.
  private var textlessErrors: [Error] {
    [
      FamilyError.noServerMessage,
      URLError(.notConnectedToInternet),
      NSError(domain: "NSURLErrorDomain", code: -1009, userInfo: [NSLocalizedDescriptionKey: "RAW SYSTEM TEXT"])
    ]
  }

  private func assertShown(_ message: String?, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(message, expected, file: file, line: line)
    XCTAssertFalse(message?.contains("RAW SYSTEM TEXT") ?? false, file: file, line: line)
  }

  private func parent() -> User {
    User(
      id: "parent-1", email: "parent@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent
    )
  }

  private func makeManagement(_ service: MockFamilyService) -> FamilyManagementViewModel {
    let auth = MockAuthManager()
    auth.setMockUser(parent())
    return FamilyManagementViewModel(
      familyService: service, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService()
    )
  }

  private func invitation() -> FamilyInvitation {
    FamilyInvitation(
      id: "i1", familyUnitId: "family-1", invitedBy: nil, invitedEmail: "gran@example.com", role: "parent",
      token: nil, status: "pending", expiresAt: nil, createdAt: nil, acceptedAt: nil, declinedAt: nil
    )
  }

  // MARK: - FamilyManagementViewModel

  func test_leave_namesLeavingTheFamily() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      let sut = makeManagement(service)
      sut.parentFamilies = [ParentFamilyData(
        familyId: "family-1", familyCode: "FAM-ABC123", familyName: "Smith", codeGeneratedAt: "x"
      )]
      service.leaveResults = [.failure(error)]
      sut.confirmLeave(sut.parentFamilies[0])

      await sut.leaveFamily()

      assertShown(sut.errorMessage, "Couldn't leave the family. \(Self.tryAgain)")
    }
  }

  func test_sendInvite_namesSendingTheInvite() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      service.shouldSucceed = false
      service.mockError = error
      let sut = makeManagement(service)
      sut.inviteEmail = "member@example.com"

      await sut.sendEmailInvite()

      assertShown(sut.errorMessage, "Couldn't send the invite. \(Self.tryAgain)")
    }
  }

  func test_revokeInvite_namesRevokingTheInvite() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      service.shouldSucceed = false
      service.mockError = error
      let sut = makeManagement(service)

      await sut.revokeInvitation(invitation())

      assertShown(sut.errorMessage, "Couldn't revoke the invite. \(Self.tryAgain)")
    }
  }

  func test_resendInvite_namesResendingTheInvite() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      service.shouldSucceed = false
      service.mockError = error
      let sut = makeManagement(service)

      await sut.resendInvitation(invitation())

      assertShown(sut.errorMessage, "Couldn't resend the invite. \(Self.tryAgain)")
    }
  }

  func test_joinFamily_namesJoiningTheFamily() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      service.shouldSucceed = false
      service.mockError = error
      let sut = makeManagement(service)
      sut.codeInput = "FAM-ABC123"

      await sut.joinFamily()

      assertShown(sut.errorMessage, "Couldn't join the family. \(Self.tryAgain)")
    }
  }

  func test_serverText_stillWinsOverTheFallback() async {
    let service = MockFamilyService()
    service.shouldSucceed = false
    service.mockError = FamilyError.serverError("This person is already a member of your family")
    let sut = makeManagement(service)
    sut.inviteEmail = "member@example.com"

    await sut.sendEmailInvite()

    XCTAssertEqual(sut.errorMessage, "This person is already a member of your family")
  }

  // MARK: - FamilySetupViewModel

  func test_setup_namesSettingUpTheFamily() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      service.shouldSucceed = false
      service.mockError = error
      let auth = MockAuthManager()
      auth.setMockUser(parent())
      let sut = FamilySetupViewModel(familyService: service, authManager: auth) {}
      await sut.checkForPendingInvite()

      await sut.createFamily()

      assertShown(sut.errorMessage, "Couldn't set up your family. \(Self.tryAgain)")
    }
  }

  // MARK: - ParentOnboardingWizardViewModel

  private func makeWizard(_ service: MockFamilyService) -> ParentOnboardingWizardViewModel {
    let auth = MockAuthManager()
    auth.setMockUser(parent())
    return ParentOnboardingWizardViewModel(
      familyService: service, authManager: auth, onboardingService: MockOnboardingService()
    )
  }

  func test_wizardSave_namesSavingTheAthletesDetails() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      service.stubbedFamilyUnit = FamilyUnit(
        id: "family-1", createdByUserId: "parent-1", familyName: "Test Family", familyCode: "FAM-TEST01",
        codeGeneratedAt: nil, createdAt: nil, updatedAt: nil, homeLatitude: nil, homeLongitude: nil
      )
      service.shouldSucceed = false
      service.mockError = error
      let sut = makeWizard(service)
      sut.playerFirstName = "Alex"
      sut.playerGraduationYear = 2028
      sut.playerSport = "Baseball"
      sut.playerDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now

      await sut.finishOnboarding()

      assertShown(sut.errorMessage, "Couldn't save your athlete's details. \(Self.tryAgain)")
      XCTAssertFalse(sut.didComplete)
    }
  }

  func test_wizardInvite_namesSendingTheInvite() async {
    for error in textlessErrors {
      let service = MockFamilyService()
      service.shouldSucceed = false
      service.mockError = error
      let sut = makeWizard(service)
      sut.inviteEmail = "coach@example.com"

      await sut.sendInvite()

      assertShown(sut.errorMessage, "Couldn't send the invite. \(Self.tryAgain)")
    }
  }

  func test_wizardLoadFamilyCode_namesLoadingTheCode() async {
    let service = MockFamilyService()
    service.shouldSucceed = false
    let sut = makeWizard(service)

    await sut.loadFamilyCode()

    assertShown(sut.errorMessage, "Couldn't load your Family Code. \(Self.tryAgain)")
  }

  // MARK: - InviteJoinViewModel

  private func makeInviteJoin(
    _ service: MockFamilyService, _ auth: MockAuthManager
  ) -> InviteJoinViewModel {
    InviteJoinViewModel(
      token: "invite-token-1", familyService: service, authManager: auth,
      turnstileTokenProvider: MockTurnstileTokenProvider(), profileService: MockProfileService()
    )
  }

  private func prepareSignup(_ sut: InviteJoinViewModel, _ service: MockFamilyService) async {
    service.stubbedInviteDetails = InviteDetails(
      invitationId: "inv-1", email: "invitee@example.com", role: "parent", familyName: "Test Family",
      inviterName: "Test Inviter", emailExists: false, prefill: nil
    )
    await sut.loadInvite()
    sut.signupFirstName = "Alex"
    sut.signupLastName = "Rivera"
    sut.signupDateOfBirth = Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now
    sut.signupPassword = "password123"
    sut.signupConfirmPassword = "password123"
    sut.signupAgreeToTerms = true
  }

  func test_inviteJoin_acceptFailure_namesConnectingToTheFamily() async {
    let accept: [Error] = textlessErrors + [AuthError.serverError("x"), AuthError.unknown(URLError(.badServerResponse))]
    for error in accept {
      let service = MockFamilyService()
      let auth = MockAuthManager()
      let sut = makeInviteJoin(service, auth)
      await prepareSignup(sut, service)
      service.shouldSucceed = false
      service.mockError = error

      await sut.signupAndConnect()

      assertShown(sut.errorMessage, "Couldn't connect you to the family. \(Self.tryAgain)")
    }
  }

  func test_inviteJoin_signupFailure_namesCreatingTheAccount() async {
    for error in [AuthError.serverError("x"), AuthError.unknown(URLError(.badServerResponse))] {
      let service = MockFamilyService()
      let auth = MockAuthManager()
      let sut = makeInviteJoin(service, auth)
      await prepareSignup(sut, service)
      auth.shouldThrowSignupError = true
      auth.mockErrorToThrow = error

      await sut.signupAndConnect()

      assertShown(sut.signupError, "Couldn't create your account. \(Self.tryAgain)")
    }
  }

  func test_inviteJoin_specificAuthError_keepsItsOwnCopy() async {
    let service = MockFamilyService()
    let auth = MockAuthManager()
    let sut = makeInviteJoin(service, auth)
    await prepareSignup(sut, service)
    auth.shouldThrowSignupError = true
    auth.mockErrorToThrow = .captchaFailed

    await sut.signupAndConnect()

    XCTAssertEqual(sut.signupError, "Couldn't verify you're human. Try the check again.")
  }
}
