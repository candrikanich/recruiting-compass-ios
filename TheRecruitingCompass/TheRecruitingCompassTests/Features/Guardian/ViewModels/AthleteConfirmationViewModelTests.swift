import XCTest
@testable import TheRecruitingCompass

@MainActor
final class AthleteConfirmationViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let alex = UnconfirmedAthlete(id: "a1", name: "Alex Athlete")
  private let sam = UnconfirmedAthlete(id: "a2", name: "Sam Sample")
  private let unnamed = UnconfirmedAthlete(id: "a3", name: nil)

  private var service: MockGuardianService!
  private var verification: StubVerificationService!
  private var auth: MockAuthManager!
  private var announcer: MockAccessibilityAnnouncer!

  override func setUp() async throws {
    service = MockGuardianService()
    service.mockConfirmations = PendingConfirmations(athletes: [alex, sam], emailVerified: true)
    verification = StubVerificationService()
    auth = MockAuthManager()
    announcer = MockAccessibilityAnnouncer()
    signIn("p1", role: .parent)
  }

  private func signIn(_ id: String, role: UserRole?) {
    let user = User(
      id: id, email: "\(id)@example.com", emailConfirmedAt: nil, fullName: "Pat Parent",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: role, dateOfBirth: nil)
    auth.setMockSession(Session(
      accessToken: "t-\(id)", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r", user: user))
    auth.user = user
  }

  private func signOut() {
    auth.user = nil
    auth.session = nil
  }

  private func makeViewModel() -> AthleteConfirmationViewModel {
    AthleteConfirmationViewModel(
      guardianService: service, emailVerificationService: verification, authManager: auth, announcer: announcer)
  }

  private func loaded() async -> AthleteConfirmationViewModel {
    let viewModel = makeViewModel()
    await viewModel.load()
    return viewModel
  }

  private func tickAndConfirm(_ athlete: UnconfirmedAthlete, on viewModel: AthleteConfirmationViewModel) async {
    viewModel.selected = athlete
    viewModel.consentAccepted = true
    await viewModel.confirm()
  }

  // MARK: - Who sees it

  func testParentLoadsTheirAthletes() async {
    let viewModel = await loaded()
    XCTAssertEqual(viewModel.athletes, [alex, sam])
    XCTAssertEqual(viewModel.parentAccountId, "p1")
  }

  func testNobodyButAParentAsksOrSees() async {
    for role in [UserRole.player, nil] {
      signIn("x", role: role)
      let viewModel = await loaded()
      XCTAssertNil(viewModel.parentAccountId)
      XCTAssertEqual(viewModel.athletes, [])
    }
    XCTAssertEqual(service.fetchConfirmationsCallCount, 0)
  }

  // MARK: - Consent

  func testOpeningSendsNothingAndStartsUnticked() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    XCTAssertFalse(viewModel.consentAccepted)
    XCTAssertTrue(service.capturedConfirmations.isEmpty)
  }

  func testTickingSendsNothingOnItsOwn() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    viewModel.consentAccepted = true
    XCTAssertTrue(service.capturedConfirmations.isEmpty)
  }

  func testUntickedBoxBlocksSubmitAndSaysWhy() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    await viewModel.confirm()
    XCTAssertTrue(service.capturedConfirmations.isEmpty)
    XCTAssertEqual(viewModel.consentError, "Please tick the box to confirm Alex Athlete's account.")
    XCTAssertEqual(announcer.announcedMessages, ["Please tick the box to confirm Alex Athlete's account."])

    viewModel.consentAccepted = true
    XCTAssertNil(viewModel.consentError)
  }

  func testConsentDoesNotCarryToAnotherAthlete() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    viewModel.consentAccepted = true
    viewModel.selected = sam
    XCTAssertFalse(viewModel.consentAccepted)
    await viewModel.confirm()
    XCTAssertTrue(service.capturedConfirmations.isEmpty)
  }

  func testReopeningTheSameAthleteStartsUnticked() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    viewModel.consentAccepted = true
    viewModel.selected = nil
    viewModel.selected = alex
    XCTAssertFalse(viewModel.consentAccepted)
  }

  func testErrorsDoNotCarryToAnotherAthlete() async {
    service.confirmError = GuardianConfirmRefusal.playerNotEligible
    let viewModel = await loaded()
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertNotNil(viewModel.errorMessage)
    viewModel.selected = sam
    XCTAssertNil(viewModel.errorMessage)
  }

  func testUntickingWhileTheTokenRenewsSendsNothing() async {
    let viewModel = await loaded()
    auth.onCurrentAccessToken = { viewModel.consentAccepted = false }
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertTrue(service.capturedConfirmations.isEmpty)
    XCTAssertNotNil(viewModel.consentError)
    XCTAssertFalse(viewModel.isSubmitting)
  }

  // MARK: - Submitting

  func testSuccessSendsTheTickedAthleteAndRemovesThem() async {
    let viewModel = await loaded()
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertEqual(service.capturedConfirmations.map(\.playerId), ["a1"])
    XCTAssertEqual(service.capturedConfirmations.map(\.consentAccepted), [true])
    XCTAssertEqual(viewModel.athletes, [sam])
    XCTAssertNil(viewModel.selected)
    XCTAssertFalse(viewModel.consentAccepted)
    XCTAssertFalse(viewModel.isSubmitting)
    XCTAssertEqual(viewModel.confirmedMessage, "Alex Athlete's account is confirmed.")
    XCTAssertEqual(announcer.announcedMessages, ["Alex Athlete's account is confirmed."])
    viewModel.dismissConfirmedMessage()
    XCTAssertNil(viewModel.confirmedMessage)
  }

  func testAthleteWithNoNameIsCalledYourAthlete() async {
    service.mockConfirmations = PendingConfirmations(athletes: [unnamed], emailVerified: true)
    let viewModel = await loaded()
    XCTAssertEqual(AthleteConfirmationViewModel.name(of: unnamed), "your athlete")
    viewModel.selected = unnamed
    await viewModel.confirm()
    XCTAssertEqual(viewModel.consentError, "Please tick the box to confirm your athlete's account.")
    viewModel.consentAccepted = true
    await viewModel.confirm()
    XCTAssertEqual(viewModel.confirmedMessage, "Your athlete's account is confirmed.")
  }

  func testNoDoubleSubmit() async {
    let viewModel = await loaded()
    var second: Task<Void, Never>?
    service.onConfirm = { [service] in
      XCTAssertTrue(viewModel.isSubmitting)
      guard service?.capturedConfirmations.count == 1 else { return }
      second = Task { await viewModel.confirm() }
      await second?.value
    }
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertEqual(service.capturedConfirmations.count, 1)
  }

  func testEveryFailureShowsItsWordingAndKeepsTheAthlete() async {
    let notListed = "You're not listed as a parent or guardian in this athlete's family."
    let general = "Couldn't confirm this account. Try again in a moment."
    let cases: [(Error, String)] = [
      (GuardianConfirmRefusal.emailNotVerified, "Verify your email address first, then confirm."),
      (GuardianConfirmRefusal.notInPlayerFamily, notListed),
      (GuardianConfirmRefusal.notParent,
       "Confirm this account from a parent or guardian account, not an athlete account."),
      (GuardianConfirmRefusal.playerNotEligible,
       "This account can't be confirmed here. Confirmation is for athletes aged 13 to 17 with a date of birth on file."),
      (GuardianServiceError.server(429, message: "Server text"), general),
      (GuardianServiceError.server(500, message: "Server text"), general),
      (URLError(.notConnectedToInternet), general)
    ]
    for (error, expected) in cases {
      service.confirmError = error
      announcer.reset()
      let viewModel = await loaded()
      await tickAndConfirm(alex, on: viewModel)
      XCTAssertEqual(viewModel.errorMessage, expected, "\(error)")
      XCTAssertEqual(announcer.announcedMessages, [expected], "\(error)")
      XCTAssertEqual(viewModel.athletes, [alex, sam])
      XCTAssertEqual(viewModel.selected, alex)
      XCTAssertFalse(viewModel.isSubmitting)
      XCTAssertNil(viewModel.confirmedMessage)
    }
  }

  func testAServerConsentRefusalAsksForTheTick() async {
    service.confirmError = GuardianConfirmRefusal.consentRequired
    let viewModel = await loaded()
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertEqual(viewModel.consentError, "Please tick the box to confirm Alex Athlete's account.")
    XCTAssertNil(viewModel.errorMessage)
  }

  // MARK: - Loading

  func testAFailedReloadKeepsTheAthletesAlreadyShown() async {
    let viewModel = await loaded()
    service.fetchConfirmationsError = URLError(.notConnectedToInternet)
    await viewModel.load()
    XCTAssertEqual(viewModel.athletes, [alex, sam])
  }

  func testAFailedFirstLoadShowsNothing() async {
    service.fetchConfirmationsError = URLError(.notConnectedToInternet)
    let viewModel = await loaded()
    XCTAssertEqual(viewModel.athletes, [])
    XCTAssertFalse(viewModel.asksToVerifyEmail)
  }

  func testALoadOlderThanAConfirmationCannotBringTheAthleteBack() async {
    let viewModel = await loaded()
    service.onFetchConfirmations = { [service] in
      service?.onFetchConfirmations = nil
      await self.tickAndConfirm(self.alex, on: viewModel)
    }
    await viewModel.load()
    XCTAssertEqual(viewModel.athletes, [sam])
  }

  func testAnAthleteConfirmedElsewhereClosesTheirForm() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    service.mockConfirmations = PendingConfirmations(athletes: [sam], emailVerified: true)
    await viewModel.load()
    XCTAssertNil(viewModel.selected)
  }

  func testAReloadKeepsTheOpenFormAndItsTick() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    viewModel.consentAccepted = true
    await viewModel.load()
    XCTAssertEqual(viewModel.selected, alex)
    XCTAssertTrue(viewModel.consentAccepted)
  }

  // MARK: - Sign out and account switch

  func testSignOutHidesEverythingAtOnceAndLoadClearsIt() async {
    let viewModel = await loaded()
    await tickAndConfirm(alex, on: viewModel)
    viewModel.selected = sam
    viewModel.consentAccepted = true
    signOut()
    XCTAssertEqual(viewModel.athletes, [])
    XCTAssertNil(viewModel.confirmedMessage)
    await viewModel.load()
    XCTAssertNil(viewModel.selected)
    XCTAssertFalse(viewModel.consentAccepted)
  }

  func testAnotherParentNeverSeesTheFirstOnesAthletes() async {
    let viewModel = await loaded()
    signIn("p2", role: .parent)
    XCTAssertEqual(viewModel.athletes, [])
    service.fetchConfirmationsError = URLError(.timedOut)
    await viewModel.load()
    XCTAssertEqual(viewModel.athletes, [])
    signIn("p1", role: .parent)
    XCTAssertEqual(viewModel.athletes, [], "Cleared, not merely hidden")
  }

  func testAnAnswerForTheLastAccountIsDropped() async {
    let viewModel = makeViewModel()
    service.onFetchConfirmations = { await MainActor.run { self.signIn("p2", role: .parent) } }
    await viewModel.load()
    XCTAssertEqual(viewModel.athletes, [])
    signIn("p1", role: .parent)
    XCTAssertEqual(viewModel.athletes, [], "Not kept for later either")
  }

  func testAccountChangeWhileTheTokenRenewsSendsNothing() async {
    let viewModel = await loaded()
    auth.onCurrentAccessToken = { self.signIn("p2", role: .parent) }
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertTrue(service.capturedConfirmations.isEmpty)
  }

  func testAConfirmationFinishingAfterAnAccountChangeSaysNothing() async {
    let viewModel = await loaded()
    service.onConfirm = { await MainActor.run { self.signIn("p2", role: .parent) } }
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertNil(viewModel.confirmedMessage)
    XCTAssertTrue(announcer.announcedMessages.isEmpty)
  }

  func testAnotherParentStartsWithNoSuccessMessage() async {
    let viewModel = await loaded()
    await tickAndConfirm(alex, on: viewModel)
    signIn("p2", role: .parent)
    await viewModel.load()
    XCTAssertNil(viewModel.confirmedMessage)
  }

  func testAnotherParentStartsWithNoResendResult() async {
    service.mockConfirmations = PendingConfirmations(athletes: [alex], emailVerified: false)
    let viewModel = await loaded()
    await viewModel.resendVerificationEmail()
    XCTAssertEqual(viewModel.resendState, .sent)
    signIn("p2", role: .parent)
    await viewModel.load()
    XCTAssertEqual(viewModel.resendState, .idle)
  }

  func testAFailureArrivingAfterAnotherParentSignsInSaysNothing() async {
    service.confirmError = GuardianConfirmRefusal.playerNotEligible
    let viewModel = await loaded()
    service.onConfirm = {
      self.signIn("p2", role: .parent)
      await viewModel.load()
      // Asserted while the first request is still in flight, so only the account change can have cleared it.
      XCTAssertFalse(viewModel.isSubmitting)
      viewModel.selected = self.sam
    }
    await tickAndConfirm(alex, on: viewModel)
    XCTAssertEqual(viewModel.selected, sam)
    XCTAssertNil(viewModel.errorMessage)
    XCTAssertNil(viewModel.consentError)
    XCTAssertTrue(announcer.announcedMessages.isEmpty, "\(announcer.announcedMessages)")
    XCTAssertFalse(viewModel.isSubmitting)
  }

  func testAResendFinishingAfterAnotherParentSignsInSaysNothing() async {
    service.mockConfirmations = PendingConfirmations(athletes: [alex], emailVerified: false)
    let viewModel = await loaded()
    verification.onResend = {
      self.signIn("p2", role: .parent)
      await viewModel.load()
    }
    await viewModel.resendVerificationEmail()
    XCTAssertEqual(viewModel.resendState, .idle)
    XCTAssertTrue(announcer.announcedMessages.isEmpty, "\(announcer.announcedMessages)")
  }

  func testAccountChangeWhileTheTokenRenewsResendsNothing() async {
    service.mockConfirmations = PendingConfirmations(athletes: [alex], emailVerified: false)
    let viewModel = await loaded()
    auth.onCurrentAccessToken = {
      self.auth.onCurrentAccessToken = nil
      self.signIn("p2", role: .parent)
      await viewModel.load()
    }
    await viewModel.resendVerificationEmail()
    XCTAssertEqual(verification.callCount, 0)
  }

  func testAReloadFindingTheEmailUnverifiedClosesTheForm() async {
    let viewModel = await loaded()
    viewModel.selected = alex
    service.mockConfirmations = PendingConfirmations(athletes: [alex, sam], emailVerified: false)
    await viewModel.load()
    XCTAssertNil(viewModel.selected)
  }

  // MARK: - Unverified email

  func testUnverifiedEmailNamesEveryAthlete() async {
    service.mockConfirmations = PendingConfirmations(athletes: [alex, sam, unnamed], emailVerified: false)
    let viewModel = await loaded()
    XCTAssertTrue(viewModel.asksToVerifyEmail)
    XCTAssertEqual(
      viewModel.verifyPrompt,
      "Verify your email address to confirm Alex Athlete, Sam Sample, and your athlete. "
        + "Check your inbox for the link.")
  }

  func testResendReportsEachOutcome() async {
    service.mockConfirmations = PendingConfirmations(athletes: [alex], emailVerified: false)
    let viewModel = await loaded()
    XCTAssertEqual(viewModel.resendState, .idle)
    verification.onResend = { XCTAssertEqual(viewModel.resendState, .sending) }
    await viewModel.resendVerificationEmail()
    XCTAssertEqual(viewModel.resendState, .sent)
    verification.fails = true
    await viewModel.resendVerificationEmail()
    XCTAssertEqual(viewModel.resendState, .failed)
    XCTAssertEqual(
      announcer.announcedMessages, ["Sent!", "We couldn't send that email. Please try again shortly."])
  }

  func testVerifyingThenReloadingOffersConfirmation() async {
    service.mockConfirmations = PendingConfirmations(athletes: [alex], emailVerified: false)
    let viewModel = await loaded()
    service.mockConfirmations = PendingConfirmations(athletes: [alex], emailVerified: true)
    await viewModel.load()
    XCTAssertTrue(viewModel.emailVerified)
    XCTAssertFalse(viewModel.asksToVerifyEmail)
  }
}

private final class StubVerificationService: EmailVerificationManaging, @unchecked Sendable {
  var fails = false
  var onResend: (@MainActor () async -> Void)?
  private(set) var callCount = 0

  func resend(accessToken: String) async throws {
    callCount += 1
    await onResend?()
    if fails { throw EmailVerificationServiceError.server(500, message: "Server text") }
  }
}
