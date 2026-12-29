import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ParentOnboardingWizardViewModelTests: XCTestCase {
  nonisolated deinit {}

  var viewModel: ParentOnboardingWizardViewModel!
  var mockFamilyService: MockFamilyService!
  var mockAuthManager: MockAuthManager!
  var mockOnboardingService: MockOnboardingService!

  override func setUp() {
    mockFamilyService = MockFamilyService()
    mockAuthManager = MockAuthManager()
    mockOnboardingService = MockOnboardingService()
    mockAuthManager.setMockUser(User(
      id: "parent-1",
      email: "parent@example.com",
      emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z",
      updatedAt: "2026-01-01T00:00:00Z",
      role: .parent
    ))
    viewModel = ParentOnboardingWizardViewModel(
      familyService: mockFamilyService,
      authManager: mockAuthManager,
      onboardingService: mockOnboardingService
    )
  }

  override func tearDown() {
    viewModel = nil
    mockFamilyService = nil
    mockAuthManager = nil
    mockOnboardingService = nil
  }

  private func yearsAgo(_ years: Int) -> Date {
    Calendar.current.date(byAdding: .year, value: -years, to: .now) ?? .now
  }

  private func fillValidDetails() {
    viewModel.playerFirstName = "Alex"
    viewModel.playerDateOfBirth = yearsAgo(16)
    viewModel.playerGraduationYear = 2028
    viewModel.playerSport = "Baseball"
  }

  // MARK: - onSportChange

  func testOnSportChange_resetsPosition() {
    viewModel.playerPosition = "Pitcher"
    viewModel.onSportChange()
    XCTAssertEqual(viewModel.playerPosition, "")
  }

  // MARK: - isPlayerUnderAge

  func testIsPlayerUnderAge_youngDOB_isTrue() {
    viewModel.playerDateOfBirth = Calendar.current.date(byAdding: .year, value: -10, to: .now) ?? .now
    XCTAssertTrue(viewModel.isPlayerUnderAge)
  }

  func testIsPlayerUnderAge_adultDOB_isFalse() {
    viewModel.playerDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now
    XCTAssertFalse(viewModel.isPlayerUnderAge)
  }

  func testIsPlayerUnderAge_noDateChosen_isFalse() {
    XCTAssertNil(viewModel.playerDateOfBirth, "no date may be assumed for the athlete")
    XCTAssertFalse(viewModel.isPlayerUnderAge)
  }

  // MARK: - isPlayerDetailsValid / missingDetailsMessage (wording matches web's onboarding/parent.vue)

  func testUntouchedForm_namesEverythingRequired() {
    XCTAssertFalse(viewModel.isPlayerDetailsValid)
    XCTAssertEqual(
      viewModel.missingDetailsMessage,
      "Enter your athlete's date of birth, graduation year, and primary sport to continue"
    )
  }

  func testEachMissingCombination_isNamedAndBlocks() {
    let combinations: [[String]] = [
      ["date of birth"],
      ["graduation year"],
      ["primary sport"],
      ["date of birth", "graduation year"],
      ["date of birth", "primary sport"],
      ["graduation year", "primary sport"]
    ]
    for missing in combinations {
      viewModel.playerDateOfBirth = missing.contains("date of birth") ? nil : yearsAgo(16)
      viewModel.playerGraduationYear = missing.contains("graduation year") ? nil : 2028
      viewModel.playerSport = missing.contains("primary sport") ? "" : "Baseball"
      let expected = "Enter your athlete's \(missing.joined(separator: " and ")) to continue"
      XCTAssertFalse(viewModel.isPlayerDetailsValid, expected)
      XCTAssertEqual(viewModel.missingDetailsMessage, expected)
    }
  }

  func testEmptyName_isAllowed() {
    fillValidDetails()
    viewModel.playerFirstName = ""
    XCTAssertTrue(viewModel.isPlayerDetailsValid)
    XCTAssertNil(viewModel.missingDetailsMessage)
  }

  func testUnderThirteen_blocksWithoutAMissingMessage() {
    fillValidDetails()
    viewModel.playerDateOfBirth = yearsAgo(10)
    XCTAssertFalse(viewModel.isPlayerDetailsValid)
    XCTAssertTrue(viewModel.isPlayerUnderAge)
    XCTAssertNil(viewModel.missingDetailsMessage, "the date field explains it")
  }

  // MARK: - isInviteStepValid

  func testIsInviteStepValid_missingAtSign_isFalse() {
    viewModel.inviteEmail = "invalid.example.com"
    XCTAssertFalse(viewModel.isInviteStepValid)
  }

  func testIsInviteStepValid_missingDot_isFalse() {
    viewModel.inviteEmail = "invalid@examplecom"
    XCTAssertFalse(viewModel.isInviteStepValid)
  }

  func testIsInviteStepValid_wellFormed_isTrue() {
    viewModel.inviteEmail = "parent@example.com"
    XCTAssertTrue(viewModel.isInviteStepValid)
  }

  private func makeFamilyUnit(id: String = "family-1", code: String? = "FAM-TEST01") -> FamilyUnit {
    FamilyUnit(
      id: id, createdByUserId: "parent-1", familyName: "Test Family", familyCode: code,
      codeGeneratedAt: nil, createdAt: nil, updatedAt: nil, homeLatitude: nil, homeLongitude: nil
    )
  }

  // MARK: - loadFamilyCode

  func testLoadFamilyCode_success_readsTheExistingFamily_neverCreatesOne() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()

    await viewModel.loadFamilyCode()

    XCTAssertEqual(mockFamilyService.createFamilyCallCount, 0)
    XCTAssertEqual(viewModel.familyCode, "FAM-TEST01")
    XCTAssertFalse(viewModel.isLoadingFamilyCode)
    XCTAssertNil(viewModel.errorMessage)
  }

  func testLoadFamilyCode_noFamily_setsErrorAndNeverCreates() async {
    mockFamilyService.stubbedFamilyUnit = nil

    await viewModel.loadFamilyCode()

    XCTAssertNil(viewModel.familyCode)
    XCTAssertEqual(mockFamilyService.createFamilyCallCount, 0)
    XCTAssertEqual(viewModel.errorMessage, "Couldn't load your Family Code. Check your connection and try again.")
  }

  func testLoadFamilyCode_failure_setsErrorAndClearsCode() async {
    mockFamilyService.shouldSucceed = false

    await viewModel.loadFamilyCode()

    XCTAssertNil(viewModel.familyCode)
    XCTAssertEqual(viewModel.errorMessage, "Couldn't load your Family Code. Check your connection and try again.")
  }

  // MARK: - A parent in two families

  func testInviteFromAFamilysCard_usesThatFamilyNotTheMostRecentlyJoinedOne() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit(id: "family-A", code: "FAM-AAAA")
    mockFamilyService.unitsById = ["family-B": makeFamilyUnit(id: "family-B", code: "FAM-BBBB")]
    let sut = ParentOnboardingWizardViewModel(
      familyUnitId: "family-B", familyService: mockFamilyService,
      authManager: mockAuthManager, onboardingService: mockOnboardingService
    )

    await sut.loadFamilyCode()
    sut.inviteEmail = "sam@example.com"
    await sut.sendInvite()

    XCTAssertEqual(sut.familyCode, "FAM-BBBB")
    XCTAssertEqual(mockFamilyService.lastInviteFamilyUnitId, "family-B")
  }

  // MARK: - sendInvite

  func testSendInvite_invalidEmail_setsErrorAndSkipsService() async {
    viewModel.inviteEmail = "not-an-email"

    await viewModel.sendInvite()

    XCTAssertEqual(viewModel.errorMessage, "Enter a valid email address")
    XCTAssertEqual(mockFamilyService.sendEmailInviteCallCount, 0)
  }

  func testSendInvite_success_setsSuccessStateAndCompletes() async {
    viewModel.inviteEmail = "coach@example.com"
    viewModel.playerFirstName = "Alex"
    viewModel.playerLastName = "Rivera"
    viewModel.playerSport = "Baseball"
    viewModel.playerGraduationYear = 2028

    await viewModel.sendInvite()

    XCTAssertEqual(mockFamilyService.sendEmailInviteCallCount, 1)
    XCTAssertEqual(mockFamilyService.lastInviteEmail, "coach@example.com")
    XCTAssertEqual(viewModel.successMessage, "Invite sent to coach@example.com!")
    XCTAssertTrue(viewModel.showSuccessToast)
    XCTAssertTrue(viewModel.didComplete)
    XCTAssertNil(viewModel.errorMessage)
  }

  func testSendInvite_trimsWhitespaceFromEmail() async {
    viewModel.inviteEmail = "  coach@example.com  "

    await viewModel.sendInvite()

    XCTAssertEqual(mockFamilyService.lastInviteEmail, "coach@example.com")
  }

  func testSendInvite_serviceThrowsFamilyError_usesErrorDescription() async {
    viewModel.inviteEmail = "coach@example.com"
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = FamilyError.notAuthenticated

    await viewModel.sendInvite()

    XCTAssertEqual(viewModel.errorMessage, FamilyError.notAuthenticated.errorDescription)
    XCTAssertFalse(viewModel.didComplete)
  }

  func testSendInvite_serviceThrowsGenericError_usesFallbackMessage() async {
    viewModel.inviteEmail = "coach@example.com"
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = NSError(domain: "test", code: 1)

    await viewModel.sendInvite()

    XCTAssertEqual(viewModel.errorMessage, "Couldn't send the invite. Check your connection and try again.")
  }

  // MARK: - finishOnboarding (single step, matches production web: no invite, no schools step)

  func testFinishOnboarding_invalidDetails_savesNothing() async {
    fillValidDetails()
    viewModel.playerDateOfBirth = nil

    await viewModel.finishOnboarding()

    XCTAssertEqual(mockFamilyService.savePlayerDetailsCallCount, 0)
    XCTAssertFalse(viewModel.didComplete)
  }

  func testFinishOnboarding_emptyName_savesTheRest() async {
    fillValidDetails()
    viewModel.playerFirstName = "  "
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit(id: "family-42")

    await viewModel.finishOnboarding()

    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.firstName, "")
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.sport, "Baseball")
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.graduationYear, 2028)
    XCTAssertTrue(viewModel.didComplete)
  }

  func testFinishOnboarding_failure_keepsEverythingTyped() async {
    fillValidDetails()
    let chosen = viewModel.playerDateOfBirth
    mockFamilyService.shouldSucceed = false

    await viewModel.finishOnboarding()

    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertEqual(viewModel.playerFirstName, "Alex")
    XCTAssertEqual(viewModel.playerDateOfBirth, chosen)
    XCTAssertEqual(viewModel.playerGraduationYear, 2028)
    XCTAssertEqual(viewModel.playerSport, "Baseball")
  }

  func testFinishOnboarding_success_firesParentOnboardingCompleteOnce() async {
    let harness = AnalyticsHarness()
    defer { harness.restore() }
    let transport = harness.transport
    fillValidDetails()
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit(id: "family-42")

    await viewModel.finishOnboarding()

    let fired = transport.events(named: "onboarding_v2_complete")
    XCTAssertEqual(fired.count, 1)
    XCTAssertEqual(fired.first?.properties["role"] as? String, "parent")
    XCTAssertNil(fired.first?.properties["firstName"], "no names to PostHog")
    XCTAssertNil(fired.first?.properties["completedItems"], "parents have no item count; never send 0")
  }

  func testFinishOnboarding_doubleTap_savesAndReportsOnce() async {
    let harness = AnalyticsHarness()
    defer { harness.restore() }
    let transport = harness.transport
    fillValidDetails()
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit(id: "family-42")

    async let first: Void = viewModel.finishOnboarding()
    async let second: Void = viewModel.finishOnboarding()
    _ = await (first, second)

    XCTAssertEqual(mockFamilyService.savePlayerDetailsCallCount, 1)
    XCTAssertEqual(transport.events(named: "onboarding_v2_complete").count, 1)
  }

  func testFinishOnboarding_whileAnInviteIsInFlight_stillRuns() async {
    fillValidDetails()
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit(id: "family-42")
    viewModel.isLoading = true

    await viewModel.finishOnboarding()

    XCTAssertEqual(mockFamilyService.savePlayerDetailsCallCount, 1, "isLoading belongs to sendInvite, not Finish")
  }

  func testFinishOnboarding_failure_doesNotFireOnboardingComplete() async {
    let harness = AnalyticsHarness()
    defer { harness.restore() }
    let transport = harness.transport
    fillValidDetails()
    mockFamilyService.stubbedFamilyUnit = nil

    await viewModel.finishOnboarding()

    XCTAssertTrue(transport.events(named: "onboarding_v2_complete").isEmpty)
  }

  func testFinishOnboarding_success_savesDetailsToTheExistingFamilyAndCompletes() async {
    viewModel.playerFirstName = "Alex"
    viewModel.playerLastName = "Rivera"
    viewModel.playerSport = "Baseball"
    viewModel.playerPosition = "Pitcher"
    viewModel.playerGraduationYear = 2028
    viewModel.playerDateOfBirth = Calendar.current.date(byAdding: .year, value: -16, to: .now) ?? .now
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit(id: "family-42")

    await viewModel.finishOnboarding()

    XCTAssertEqual(mockFamilyService.createFamilyCallCount, 0)
    XCTAssertEqual(mockFamilyService.savePlayerDetailsCallCount, 1)
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetailsFamilyId, "family-42")
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.firstName, "Alex")
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.lastName, "Rivera")
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.sport, "Baseball")
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.position, "Pitcher")
    XCTAssertEqual(mockFamilyService.lastSavePlayerDetails?.graduationYear, 2028)
    XCTAssertNotNil(mockFamilyService.lastSavePlayerDetails?.playerDob)
    XCTAssertEqual(mockFamilyService.sendEmailInviteCallCount, 0)
    XCTAssertEqual(viewModel.familyCode, "FAM-TEST01")
    XCTAssertTrue(viewModel.didComplete)
    XCTAssertNil(viewModel.errorMessage)

    // Matches web's goToDashboard(): completeOnboarding writes the shared
    // phase_milestone_data.onboarding_complete flag web's middleware gates on.
    XCTAssertEqual(mockOnboardingService.completeOnboardingCallCount, 1)
    XCTAssertEqual(mockOnboardingService.lastStartingPhase, "freshman")
  }

  func testFinishOnboarding_completeOnboardingFails_stillCompletesLocally() async {
    fillValidDetails()
    mockOnboardingService.shouldThrowError = true
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()

    await viewModel.finishOnboarding()

    // Matches web: a failed completeOnboarding() is logged, never blocks reaching the dashboard.
    XCTAssertEqual(mockOnboardingService.completeOnboardingCallCount, 1)
    XCTAssertTrue(viewModel.didComplete)
    XCTAssertNil(viewModel.errorMessage)
  }

  func testFinishOnboarding_noFamily_setsErrorAndNeverCreatesOne() async {
    fillValidDetails()
    mockFamilyService.stubbedFamilyUnit = nil

    await viewModel.finishOnboarding()

    XCTAssertEqual(mockFamilyService.createFamilyCallCount, 0)
    XCTAssertEqual(mockFamilyService.savePlayerDetailsCallCount, 0)
    XCTAssertFalse(viewModel.didComplete)
    XCTAssertNotNil(viewModel.errorMessage)
  }

  func testFinishOnboarding_familyLookupFails_setsErrorAndSkipsCompletion() async {
    fillValidDetails()
    mockFamilyService.shouldSucceed = false
    mockFamilyService.mockError = FamilyError.notAuthenticated

    await viewModel.finishOnboarding()

    XCTAssertEqual(viewModel.errorMessage, FamilyError.notAuthenticated.errorDescription)
    XCTAssertEqual(mockFamilyService.savePlayerDetailsCallCount, 0)
    XCTAssertFalse(viewModel.didComplete)
  }

  // MARK: - resolveExit (first-run school step, ios#488)

  private func member(role: String, userId: String? = nil) -> FamilyMember {
    FamilyMember(
      id: "m-\(role)", userId: userId ?? "u-\(role)", familyUnitId: "family-1", role: role,
      addedAt: nil, user: nil, canRemove: nil, removeBlockedReason: nil
    )
  }

  func testResolveExit_completedWithAnAthlete_goesToTheSchoolStepForThatAthlete() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()
    mockFamilyService.stubbedFamilyMembers = [member(role: "parent"), member(role: "player", userId: "athlete-7")]
    viewModel.didComplete = true
    let exit = await viewModel.resolveExit()
    XCTAssertEqual(exit, .schoolStep(athleteUserId: "athlete-7"))
  }

  func testResolveExit_completedWithNoAthlete_goesToTheSchoolStepWithNoAthlete() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()
    mockFamilyService.stubbedFamilyMembers = [member(role: "parent")]
    viewModel.didComplete = true
    let exit = await viewModel.resolveExit()
    XCTAssertEqual(exit, .schoolStep(athleteUserId: nil))
  }

  func testResolveExit_notCompleted_goesToTheDashboardEvenWithAnAthlete() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()
    mockFamilyService.stubbedFamilyMembers = [member(role: "player")]
    viewModel.didComplete = false
    let exit = await viewModel.resolveExit()
    XCTAssertEqual(exit, .dashboard)
  }

  func testResolveExit_membersReadFails_stillGoesToTheSchoolStepButWithNoAthlete() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()
    mockFamilyService.stubbedFamilyMembers = [member(role: "player")]
    mockFamilyService.shouldSucceed = false
    viewModel.didComplete = true
    let exit = await viewModel.resolveExit()
    XCTAssertEqual(exit, .schoolStep(athleteUserId: nil))
  }

  func testResolveExit_secondReportWhileResolving_isIgnored() async throws {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()
    mockFamilyService.stubbedFamilyMembers = [member(role: "player")]
    mockFamilyService.fetchFamilyMembersGate = { _ in try? await Task.sleep(for: .milliseconds(300)) }
    viewModel.didComplete = true

    let first = Task { await self.viewModel.resolveExit() }
    try await Task.sleep(for: .milliseconds(100))
    let cancelDuringCheck = await viewModel.resolveExit()

    XCTAssertNil(cancelDuringCheck)
    let firstResult = await first.value
    XCTAssertEqual(firstResult, .schoolStep(athleteUserId: "u-player"))
  }

  func testResolveExit_cancelThenComplete_staysOnTheDashboardPath() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()
    mockFamilyService.stubbedFamilyMembers = [member(role: "player")]
    viewModel.didComplete = false
    let cancel = await viewModel.resolveExit()
    viewModel.didComplete = true
    let later = await viewModel.resolveExit()
    XCTAssertEqual(cancel, .dashboard)
    XCTAssertNil(later)
  }

  func testResolveExit_completeThenCancel_keepsTheSchoolStep() async {
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit()
    mockFamilyService.stubbedFamilyMembers = [member(role: "player")]
    viewModel.didComplete = true
    let complete = await viewModel.resolveExit()
    let cancel = await viewModel.resolveExit()
    XCTAssertEqual(complete, .schoolStep(athleteUserId: "u-player"))
    XCTAssertNil(cancel)
  }

  func testFinishOnboarding_afterSuccess_cannotBeTappedAgainWhileTheExitResolves() async {
    fillValidDetails()
    mockFamilyService.stubbedFamilyUnit = makeFamilyUnit(id: "family-42")

    await viewModel.finishOnboarding()
    await viewModel.finishOnboarding()

    XCTAssertEqual(mockFamilyService.savePlayerDetailsCallCount, 1)
  }
}
