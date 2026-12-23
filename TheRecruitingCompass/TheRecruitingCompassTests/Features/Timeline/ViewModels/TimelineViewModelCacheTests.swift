import XCTest
@testable import TheRecruitingCompass

/// ios#868: the athlete's last steps paint while the overview request runs.
@MainActor
final class TimelineViewModelCacheTests: XCTestCase {
  nonisolated deinit {}

  private var directory: URL!
  private var cache: DashboardCache!
  private var api: MockTimelineAPIService!
  private var auth: MockAuthManager!
  private var family: FamilyManager!
  private var sut: TimelineViewModel!

  override func setUp() async throws {
    directory = URL.temporaryDirectory.appending(path: "TimelineCache-\(UUID().uuidString)", directoryHint: .isDirectory)
    cache = DashboardCache(directory: directory)
    api = MockTimelineAPIService()
    auth = MockAuthManager()
    family = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth)
    sut = makeViewModel()
    api.stubbedPhase = .junior
    api.stubbedWhatMatters = [step("fresh")]
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
    sut = nil
    family = nil
    auth = nil
    api = nil
  }

  private func makeViewModel() -> TimelineViewModel {
    let viewModel = TimelineViewModel(
      tasksService: MockTasksService(), apiService: api, preferenceService: MockPreferenceManager(),
      authManager: auth, familyManager: family, dashboardService: MockDashboardService(),
      overviewErrorReporter: { _ in }, dashboardCache: cache
    )
    viewModel.isOverviewEnabled = { true }
    viewModel.isCacheEnabled = { true }
    return viewModel
  }

  private func step(_ id: String) -> WhatMattersItem {
    WhatMattersItem(taskId: id, title: "Step \(id)", whyItMatters: "why", category: "c", priority: 1, isRequired: true)
  }

  private var scope: DashboardCacheScope {
    family.dashboardCacheScope(userId: auth.user?.id)!
  }

  private func seed(_ scope: DashboardCacheScope? = nil) {
    let overview = AthleteOverviewResponse(
      phase: AthletePhaseResponse(
        phase: .senior, graduationYearOnFile: true,
        milestoneProgress: MilestoneProgress(phase: .senior, required: [], completed: [], remaining: [], percentComplete: 0),
        canAdvance: false),
      status: AthleteStatusResponse(
        score: 10, label: .atRisk, color: "red",
        breakdown: StatusScoreBreakdown(
          taskCompletionRate: 0, interactionFrequencyScore: 0, coachInterestScore: 0, academicStandingScore: 0)),
      whatMattersNow: [step("saved")])
    cache.save(overview, .overview, scope: scope ?? self.scope, savedAt: .now)
  }

  private var storedSteps: [String]? {
    cache.load(AthleteOverviewResponse.self, .overview, scope: scope)?.value.whatMattersNow.map(\.taskId)
  }

  private func stepsDuringLoad() async -> [String] {
    let seen = Seen()
    let viewModel = sut!
    api.fetchOverviewGate = { await seen.record(viewModel.nextSteps.map(\.taskId)) }
    await sut.loadSummary()
    return await seen.steps
  }

  private actor Seen {
    var steps: [String] = []
    func record(_ steps: [String]) { self.steps = steps }
  }

  func testSavedStepsShowWhileTheRequestRunsThenTheFreshOnesReplaceThem() async {
    seed()

    let during = await stepsDuringLoad()

    XCTAssertEqual(during, ["saved"])
    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["fresh"])
    XCTAssertEqual(storedSteps, ["fresh"])
  }

  private func widgetUpdate() -> NextUpWidgetUpdate {
    DashboardViewModel(familyManager: family).widgetPublication(
      content: NextUpContent(.init(schoolCount: 1, coachCount: 1)), timeline: sut, isShown: true, isParent: false,
      athleteFullName: nil).update
  }

  func testAForbiddenOverviewClearsTheWidgetUntilStepsLoadAgain() async {
    api.overviewError = TimelineAPIError.http(403)
    api.routeError = TimelineAPIError.http(403)
    await sut.loadSummary()
    XCTAssertEqual(widgetUpdate(), .clear)

    api.overviewError = nil
    api.routeError = nil
    await sut.loadSummary()
    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  func testStepsFromTheThreeRoutesAlsoEndARefusal() async {
    api.overviewError = TimelineAPIError.http(403)
    api.routeError = TimelineAPIError.http(403)
    await sut.loadSummary()
    XCTAssertEqual(widgetUpdate(), .clear)

    sut.isOverviewEnabled = { false }
    api.routeError = nil
    await sut.loadSummary()
    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  func testAForbiddenAthleteDoesNotClearTheNextAthletesWidget() async {
    api.overviewError = TimelineAPIError.http(403)
    api.routeError = TimelineAPIError.http(403)
    await sut.loadSummary()
    XCTAssertEqual(widgetUpdate(), .clear)

    ParentViewingAthleteFixture.selectSecondAthlete(in: family)

    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  func testAnUnreachableTimelineLeavesTheWidgetAlone() async {
    api.shouldThrowError = true
    await sut.loadSummary()
    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  /// The Home Screen widget waits on this, so it never dates saved steps as new.
  func testSavedStepsAreMarkedUntilFreshOnesArrive() async {
    seed()
    api.shouldThrowError = true
    await sut.loadSummary()
    XCTAssertTrue(sut.isShowingCachedOverview)
    XCTAssertEqual(widgetUpdate(), .keep)

    api.shouldThrowError = false
    await sut.loadSummary()
    XCTAssertFalse(sut.isShowingCachedOverview)
  }

  func testAnotherAthletesSavedStepsNeverShow() async {
    let mine = scope
    seed(DashboardCacheScope(
      userId: mine.userId, familyUnitId: mine.familyUnitId, athleteId: "someone-else", role: mine.role))

    let during = await stepsDuringLoad()

    XCTAssertEqual(during, [])
  }

  func testAFailedRefreshKeepsTheSavedSteps() async {
    seed()
    api.shouldThrowError = true

    await sut.loadSummary()

    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["saved"])
    XCTAssertEqual(sut.summaryCard.stepsUnavailable, false)
  }

  func testAFailedStepsRouteKeepsTheSavedSteps() async {
    seed()
    api.shouldThrowOverview = true
    api.shouldThrowWhatMatters = true

    await sut.loadSummary()

    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["saved"])
    XCTAssertFalse(sut.stepsFailed)
  }

  func testAForbiddenAthleteLosesTheSavedStepsOnScreenAndOnDisk() async {
    seed()
    api.overviewError = TimelineAPIError.http(403)
    api.shouldThrowError = true

    await sut.loadSummary()

    XCTAssertEqual(sut.nextSteps.map(\.taskId), [])
    XCTAssertNil(storedSteps)
  }

  private func switchToSecondAthleteAndLoadThem() async {
    api.fetchOverviewGate = nil
    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    await sut.loadSummary()
    api.overviewError = TimelineAPIError.http(403)
  }

  func testAForbiddenResponseThatLandsAfterAnAthleteSwitchDropsOnlyTheRequestedAthletesSteps() async {
    let requested = scope
    seed()
    api.fetchOverviewGate = { [unowned self] in await switchToSecondAthleteAndLoadThem() }

    await sut.loadSummary()

    XCTAssertNil(cache.load(AthleteOverviewResponse.self, .overview, scope: requested))
    XCTAssertEqual(storedSteps, ["fresh"], "the athlete now on screen keeps their copy")
    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["fresh"])
    XCTAssertTrue(sut.isPhaseResolved)
  }

  private func switchToSecondAthleteThenForbidTheRoutes() async {
    api.fetchPhaseGate = nil
    api.shouldThrowOverview = false
    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    await sut.loadSummary()
    api.routeError = TimelineAPIError.http(403)
  }

  func testAForbiddenRouteThatLandsAfterAnAthleteSwitchDropsOnlyTheRequestedAthletesSteps() async {
    let requested = scope
    seed()
    api.shouldThrowOverview = true
    api.fetchPhaseGate = { [unowned self] in await switchToSecondAthleteThenForbidTheRoutes() }

    await sut.loadSummary()

    XCTAssertNil(cache.load(AthleteOverviewResponse.self, .overview, scope: requested))
    XCTAssertEqual(storedSteps, ["fresh"], "the athlete now on screen keeps their copy")
    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["fresh"])
  }

  // Deliberately unlike Home, which treats a 401 as a refusal: here it can be a stale token, and 403 is how this
  // API says the athlete is off limits.
  func testAnUnauthorizedTimelineKeepsTheSavedSteps() async {
    for error in [TimelineAPIError.unauthorized, .http(401)] {
      seed()
      api.overviewError = error
      api.routeError = error

      await sut.loadSummary()

      XCTAssertEqual(sut.nextSteps.map(\.taskId), ["saved"], "\(error)")
      XCTAssertEqual(storedSteps, ["saved"], "\(error)")
    }
  }

  func testAForbiddenAthleteLosesStepsThatWereAlreadyOnScreen() async {
    await sut.loadSummary()
    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["fresh"])
    api.overviewError = TimelineAPIError.http(403)
    api.routeError = TimelineAPIError.http(403)

    await sut.loadSummary()

    // The Timeline screen lists these directly, resolved phase or not.
    XCTAssertEqual(sut.whatMattersItems.map(\.taskId), [])
    XCTAssertNil(sut.currentTask)
    XCTAssertNil(storedSteps)
  }

  func testAForbiddenRouteDropsTheSavedStepsWhenTheOverviewWasOnlyUnreachable() async {
    seed()
    api.shouldThrowOverview = true
    api.routeError = TimelineAPIError.http(403)

    await sut.loadSummary()

    XCTAssertEqual(sut.nextSteps.map(\.taskId), [])
    XCTAssertNil(storedSteps)
  }

  func testAForbiddenStepsRouteDropsTheSavedSteps() async {
    seed()
    api.shouldThrowOverview = true
    api.whatMattersError = TimelineAPIError.http(403)

    await sut.loadSummary()

    XCTAssertEqual(sut.nextSteps.map(\.taskId), [])
    XCTAssertNil(storedSteps)
  }

  func testAServerErrorOnEveryRouteKeepsTheSavedSteps() async {
    seed()
    api.overviewError = TimelineAPIError.http(500)
    api.routeError = TimelineAPIError.http(500)

    await sut.loadSummary()

    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["saved"])
    XCTAssertEqual(storedSteps, ["saved"])
  }

  func testAForbiddenResponseWithTheCacheSwitchOffStillRemovesTheFile() async {
    seed()
    sut.isCacheEnabled = { false }
    api.overviewError = TimelineAPIError.http(403)

    await sut.loadSummary()

    XCTAssertNil(storedSteps)
  }

  func testAResponseThatLandsAfterTheAccountChangedIsNotSaved() async {
    let mine = scope
    let auth = auth!
    api.fetchOverviewGate = {
      await MainActor.run {
        auth.setMockUser(
          User(
            id: "someone-else", email: "x@example.com", emailConfirmedAt: nil, fullName: nil,
            createdAt: "", updatedAt: "", role: nil, dateOfBirth: nil))
      }
    }

    await sut.loadSummary()

    XCTAssertNil(cache.load(AthleteOverviewResponse.self, .overview, scope: mine))
  }

  func testTheKillSwitchStopsBothReadingAndWriting() async {
    seed()
    let defaults = UserDefaults(suiteName: "TimelineCache-\(UUID().uuidString)")!
    defaults.set([FeatureKey.dashboardCache.rawValue], forKey: FeatureFlagStore.persistedKey)
    sut.useFeatureFlags(FeatureFlagStore(service: MockFeatureFlagService(), defaults: defaults))

    let during = await stepsDuringLoad()

    XCTAssertEqual(during, [])
    XCTAssertEqual(storedSteps, ["saved"])
  }

  func testWithTheOverviewSwitchedOffTheSavedOverviewIsNotShown() async {
    seed()
    sut.isOverviewEnabled = { false }
    api.shouldThrowError = true

    await sut.loadSummary()

    XCTAssertEqual(sut.nextSteps.map(\.taskId), [])
  }
}
