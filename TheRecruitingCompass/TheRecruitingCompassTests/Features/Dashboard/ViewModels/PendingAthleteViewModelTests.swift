import Testing
import Foundation
@testable import TheRecruitingCompass

@Suite("PendingAthleteViewModel: a parent's first-run before the athlete joins (web#1540)")
@MainActor
struct PendingAthleteViewModelTests {

  private let november2026 = Date(timeIntervalSince1970: 1_795_000_000)

  private func makeSUT(
    service: MockPendingAthleteService = MockPendingAthleteService(),
    dashboard: MockDashboardService = MockDashboardService(),
    family: MockFamilyService = MockFamilyService()
  ) -> PendingAthleteViewModel {
    PendingAthleteViewModel(service: service, dashboardService: dashboard, familyService: family)
  }

  private func serviceWithRiley() -> MockPendingAthleteService {
    let service = MockPendingAthleteService()
    service.pendingByFamily["family-1"] = PendingAthlete(athleteFirstName: "Riley", graduationYear: 2028)
    service.catalog = [TaskRow.stub(id: "a"), TaskRow.stub(id: "b", grade: 9)]
    return service
  }

  @Test func showsTheAthletesNameStepsAndTheFamilysSchool() async {
    let dashboard = MockDashboardService()
    dashboard.stubbedFirstRunSignals = FirstRunSignals(coachCount: 0, conversationCount: 0, favoriteSchoolName: "State")
    let sut = makeSUT(service: serviceWithRiley(), dashboard: dashboard)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.isLoaded)
    #expect(sut.heading == "Riley's junior year steps")
    #expect(sut.note == "Riley completes these after joining.")
    #expect(sut.steps.map(\.taskId) == ["a"])
    #expect(sut.favoriteSchoolName == "State")
    #expect(dashboard.requestedFirstRunSignalFamilyUnitIds == ["family-1"])
  }

  @Test func readsTheCatalogForTheStagedGradeOnly() async {
    let service = serviceWithRiley()
    let sut = makeSUT(service: service)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(service.requestedCatalogGrades == [11])
  }

  @Test func withoutAStagedGraduationYearThereAreNoStepsAndNoCatalogRead() async {
    let service = MockPendingAthleteService()
    service.pendingByFamily["family-1"] = PendingAthlete(athleteFirstName: "Riley", graduationYear: nil)
    let sut = makeSUT(service: service)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.steps.isEmpty)
    #expect(service.requestedCatalogGrades.isEmpty)
    #expect(sut.isLoaded)
  }

  @Test func nothingStagedStillLoadsWithNoStepsOrName() async {
    let service = MockPendingAthleteService()
    service.pendingByFamily["family-1"] = .some(nil)
    let sut = makeSUT(service: service)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.isLoaded)
    #expect(service.requestedCatalogGrades.isEmpty)
  }

  @Test func theSchoolShowsWithoutSteps() async {
    let dashboard = MockDashboardService()
    dashboard.stubbedFirstRunSignals = FirstRunSignals(coachCount: 0, conversationCount: 0, favoriteSchoolName: "State")
    let sut = makeSUT(dashboard: dashboard)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.isLoaded)
    #expect(sut.steps.isEmpty)
  }

  @Test func nothingIsLoadedUntilTheFirstLoadFinishes() {
    #expect(!makeSUT().isLoaded)
  }

  @Test func noFamilyMeansNoRequests() async {
    let service = serviceWithRiley()
    let dashboard = MockDashboardService()
    let sut = makeSUT(service: service, dashboard: dashboard)

    await sut.load(familyUnitId: nil, referenceDate: november2026)

    #expect(service.requestedFamilyIds.isEmpty)
    #expect(dashboard.requestedFirstRunSignalFamilyUnitIds.isEmpty)
    #expect(!sut.isLoaded)
  }

  @Test func aFailedStepsReadStillShowsTheSchool() async {
    let service = serviceWithRiley()
    service.pendingError = URLError(.notConnectedToInternet)
    let dashboard = MockDashboardService()
    dashboard.stubbedFirstRunSignals = FirstRunSignals(coachCount: 0, conversationCount: 0, favoriteSchoolName: "State")
    let sut = makeSUT(service: service, dashboard: dashboard)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.steps.isEmpty)
    #expect(sut.favoriteSchoolName == "State")
    #expect(sut.isLoaded)
  }

  @Test func aFailedCatalogReadShowsNoStepsRatherThanAGuess() async {
    let service = serviceWithRiley()
    service.catalogError = URLError(.timedOut)
    let sut = makeSUT(service: service)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.steps.isEmpty)
    #expect(sut.athleteFirstName == "Riley")
    #expect(sut.isLoaded)
  }

  @Test func aFailedReloadKeepsWhatWasAlreadyShown() async {
    let service = serviceWithRiley()
    let dashboard = MockDashboardService()
    dashboard.stubbedFirstRunSignals = FirstRunSignals(coachCount: 0, conversationCount: 0, favoriteSchoolName: "State")
    let family = MockFamilyService()
    family.stubbedPendingInvitations = [invite()]
    let sut = makeSUT(service: service, dashboard: dashboard, family: family)
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    service.pendingError = URLError(.notConnectedToInternet)
    dashboard.shouldThrowFetchFirstRunSignals = true
    family.shouldSucceed = false
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.athleteFirstName == "Riley")
    #expect(sut.heading == "Riley's junior year steps")
    #expect(sut.steps.map(\.taskId) == ["a"])
    #expect(sut.favoriteSchoolName == "State")
    #expect(sut.invitation(for: "parent-1")?.id == "inv-1")
  }

  @Test func aReloadThatFindsNoInviteClearsTheOldOne() async {
    let family = MockFamilyService()
    family.stubbedPendingInvitations = [invite()]
    let sut = makeSUT(family: family)
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    family.stubbedPendingInvitations = []
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.invitation(for: "parent-1") == nil)
  }

  @Test func aFailedSchoolReadStillShowsTheSteps() async {
    let dashboard = MockDashboardService()
    dashboard.shouldThrowFetchFirstRunSignals = true
    let sut = makeSUT(service: serviceWithRiley(), dashboard: dashboard)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.steps.map(\.taskId) == ["a"])
    #expect(sut.favoriteSchoolName == nil)
    #expect(sut.isLoaded)
  }

  @Test func switchingFamilyNeverShowsThePreviousFamilysAthlete() async {
    let service = serviceWithRiley()
    let sut = makeSUT(service: service)
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)
    #expect(sut.athleteFirstName == "Riley")

    service.pendingError = URLError(.notConnectedToInternet)
    await sut.load(familyUnitId: "family-2", referenceDate: november2026)

    #expect(sut.athleteFirstName == nil)
    #expect(sut.steps.isEmpty)
    #expect(sut.isLoaded)
  }

  @Test func theAthleteJoiningClearsTheCard() async {
    let sut = makeSUT(service: serviceWithRiley())
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)
    #expect(sut.isLoaded)

    await sut.load(familyUnitId: nil, referenceDate: november2026)

    #expect(!sut.isLoaded)
    #expect(sut.steps.isEmpty)
  }

  @Test func aSlowAnswerForThePreviousFamilyDoesNotLandOverTheCurrentOne() async {
    let service = serviceWithRiley()
    service.pendingByFamily["family-2"] = PendingAthlete(athleteFirstName: "Sam", graduationYear: 2028)
    let gate = AsyncGate(blockedEntries: 1)
    service.pendingGate = { _ in await gate.wait() }
    let sut = makeSUT(service: service)

    let stale = Task { await sut.load(familyUnitId: "family-1", referenceDate: november2026) }
    #expect(await gate.untilEntered())
    await sut.load(familyUnitId: "family-2", referenceDate: november2026)
    gate.open()
    await stale.value

    #expect(sut.athleteFirstName == "Sam")
  }

  @Test func theNameFallsBackWhenTheParentStagedNone() async {
    let service = MockPendingAthleteService()
    service.pendingByFamily["family-1"] = PendingAthlete(athleteFirstName: nil, graduationYear: 2028)
    service.catalog = [TaskRow.stub(id: "a")]
    let sut = makeSUT(service: service)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.heading == "Your athlete's junior year steps")
    #expect(sut.note.hasPrefix("Your athlete completes"))
  }

  // MARK: - The invite

  private func invite(
    id: String = "inv-1", family: String = "family-1", by: String = "parent-1", role: String = "player",
    expires: String = "2099-01-01T00:00:00.123+00:00"
  ) -> FamilyInvitation {
    FamilyInvitation(
      id: id, familyUnitId: family, invitedBy: by, invitedEmail: "riley@example.com", role: role, token: nil,
      status: "pending", expiresAt: expires, createdAt: nil, acceptedAt: nil, declinedAt: nil)
  }

  @Test func findsTheAthletesInviteInThisFamilyOnly() async {
    let family = MockFamilyService()
    family.stubbedPendingInvitations = [
      invite(id: "other-family", family: "family-2"), invite(id: "a-parent", role: "parent"), invite(id: "mine")
    ]
    let sut = makeSUT(family: family)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.invitation(for: "parent-1")?.id == "mine")
    #expect(sut.invitation(for: "parent-2")?.id == "mine")
  }

  @Test func anotherParentsExpiredInviteLeavesRoomForANewOne() async {
    let family = MockFamilyService()
    family.stubbedPendingInvitations = [invite(expires: "2026-01-01T00:00:00.123+00:00")]
    let sut = makeSUT(family: family)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.invitation(for: "parent-1")?.isExpired == true)
    #expect(sut.invitation(for: "parent-2") == nil)
  }

  @Test func aFailedInviteReadStillLoadsTheCard() async {
    let family = MockFamilyService()
    family.shouldSucceed = false
    let sut = makeSUT(service: serviceWithRiley(), family: family)

    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    #expect(sut.isLoaded)
    #expect(sut.invitation(for: "parent-1") == nil)
    #expect(sut.athleteFirstName == "Riley")
  }

  @Test func resendingReportsSuccessAndReloadsTheReplacedInvite() async {
    let family = MockFamilyService()
    family.stubbedPendingInvitations = [invite()]
    let sut = makeSUT(family: family)
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    family.stubbedPendingInvitations = [invite(id: "inv-2")]
    await sut.resendInvite()

    #expect(family.lastResendId == "inv-1")
    #expect(sut.resendOutcome == .sent)
    #expect(sut.invitation(for: "parent-1")?.id == "inv-2")
  }

  @Test func aFailedResendSaysSoAndKeepsTheInvite() async {
    let family = MockFamilyService()
    family.stubbedPendingInvitations = [invite()]
    let sut = makeSUT(family: family)
    await sut.load(familyUnitId: "family-1", referenceDate: november2026)

    family.shouldSucceed = false
    await sut.resendInvite()

    guard case .failed(let message) = sut.resendOutcome else {
      Issue.record("a failed resend must be reported")
      return
    }
    #expect(!message.isEmpty)
    #expect(sut.invitation(for: "parent-1")?.id == "inv-1")
  }
}
