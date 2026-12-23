import XCTest
@testable import TheRecruitingCompass

/// Dashboard perf Phase 2, PR-F: the body loads from `dashboard_summary_v1` behind the `dashboardSummaryRPC` kill switch.
@MainActor
final class DashboardViewModelSummaryRPCTests: XCTestCase {
  nonisolated deinit {}
  private var auth: MockAuthManager!
  private var dashboard: MockDashboardService!
  private var summary: MockDashboardSummaryService!
  private var familyService: MockFamilyService!
  private var preferences: MockPreferenceService!
  private var familyManager: FamilyManager!
  private var reported: [Error] = []
  private var clock: TestClock!
  private var sut: DashboardViewModel!

  override func setUp() async throws {
    try await super.setUp()
    auth = MockAuthManager()
    dashboard = MockDashboardService()
    summary = MockDashboardSummaryService()
    familyService = MockFamilyService()
    preferences = MockPreferenceService()
    reported = []
    clock = TestClock()
    let clock = clock!
    familyManager = FamilyManager(
      familyService: familyService, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService()
    )
    sut = DashboardViewModel(
      authManager: auth,
      dashboardService: dashboard,
      taskStorage: MockQuickTaskStorage(),
      familyManager: familyManager,
      preferenceService: preferences,
      videoLinksService: MockVideoLinksService(),
      summaryService: summary,
      summaryErrorReporter: { [unowned self] in reported.append($0) },
      now: { clock.now }
    )
    await signIn()
  }

  override func tearDown() async throws {
    sut = nil
    familyManager = nil
    try await super.tearDown()
  }

  /// The dashboard-body reads: stats (itself several counts), events, metrics, schools, coaches, the 30-day window
  /// and the latest-interaction lookup.
  private var perTableBodyRequests: Int {
    dashboard.fetchStatsCallCount + dashboard.fetchEventsCallCount + dashboard.fetchMetricsCallCount
      + dashboard.fetchSchoolsCallCount + dashboard.fetchCoachesCallCount + dashboard.fetchInteractionsSinceCallCount
      + dashboard.fetchLatestInteractionCallCount
  }

  // MARK: - Enabled

  func testEnabledLoadMakesOneBodyRequestAndNoPerTableReads() async {
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(summary.callCount, 1)
    XCTAssertEqual(perTableBodyRequests, 0)
  }

  func testEnabledLoadSendsTheSelectedFamilyAndTheDeviceTimeZone() async {
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(summary.lastFamilyUnitId, "family-1")
    XCTAssertEqual(summary.lastTimeZone, TimeZone.current.identifier)
  }

  func testEnabledLoadFillsTheSameStateThePerTableReadsFill() async {
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(sut.stats?.schoolCount, 2)
    XCTAssertEqual(sut.stats?.upcomingEventCount, 3)
    XCTAssertEqual(sut.events.map(\.id), ["e1"])
    XCTAssertEqual(sut.metrics.map(\.id), ["m1"])
    XCTAssertEqual(sut.allSchools.map(\.name), ["Alpha U", "Beta College"])
    XCTAssertEqual(sut.coachesNeedingFollowup.map(\.id), ["c1"])
    XCTAssertEqual(sut.coachFollowupTotal, 6)
    XCTAssertEqual(sut.coachTotal, 7)
    XCTAssertEqual(sut.interactionTrends.map(\.count).reduce(0, +), 2)
    XCTAssertNotNil(sut.interactionTrendsLastDate)
    XCTAssertFalse(sut.statsLoadFailed)
    XCTAssertNil(sut.errorMessage)
    XCTAssertTrue(reported.isEmpty)
  }

  func testEnabledLoadStillLoadsTheWidgetsTheSummaryDoesNotCover() async {
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(dashboard.fetchSuggestionsCallCount, 1)
  }

  func testHiddenWidgetsStayEmptyEvenThoughTheSummaryCarriesTheirData() async {
    var visibility = DashboardWidgetVisibility.default
    visibility.widgets.eventsSummary = false
    visibility.widgets.performanceSummary = false
    visibility.widgets.interactionTrendChart = false
    visibility.widgets.coachFollowupWidget = false
    preferences.stubbedDashboardVisibility = visibility
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(summary.callCount, 1)
    XCTAssertTrue(sut.events.isEmpty)
    XCTAssertTrue(sut.metrics.isEmpty)
    XCTAssertTrue(sut.interactionTrends.isEmpty)
    XCTAssertNil(sut.interactionTrendsLastDate)
    XCTAssertTrue(sut.coachesNeedingFollowup.isEmpty)
    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertEqual(sut.schoolNames, ["s1": "Alpha U", "s2": "Beta College"])
    XCTAssertNil(sut.coachFollowupTotal)
    XCTAssertEqual(sut.stats?.schoolCount, 2)
  }

  func testAParentWithNoPlayerLoadsEmptyNotFailed() async {
    summary.result = .success(DashboardSummaryFixtures.decode(DashboardSummaryFixtures.noPlayerJSON))
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(perTableBodyRequests, 0)
    XCTAssertFalse(sut.statsLoadFailed)
    XCTAssertTrue(sut.isEmpty)
    XCTAssertTrue(sut.events.isEmpty)
  }

  func testAFreshSummaryLoadCountsAsLoaded() async {
    sut.isSummaryRPCEnabled = { true }

    await sut.loadIfStale()
    await sut.loadIfStale()

    XCTAssertEqual(summary.callCount, 1)
  }

  func testComingBackToTheAppReloadsOnlyAfterADay() async {
    sut.isSummaryRPCEnabled = { true }
    await sut.loadIfStale()

    clock.now += 23 * 3600
    await sut.loadIfStale(after: DashboardViewModel.foregroundFreshnessWindow)
    XCTAssertEqual(summary.callCount, 1)

    clock.now += 2 * 3600
    await sut.loadIfStale(after: DashboardViewModel.foregroundFreshnessWindow)
    XCTAssertEqual(summary.callCount, 2)
    XCTAssertEqual(sut.lastLoadedAt, clock.now, "The widget saves the step again only when this moves")
  }

  // MARK: - Kill switch

  func testDisabledLoadNeverCallsTheRPCAndReadsEveryTable() async {
    await sut.fetchDashboardData()

    XCTAssertEqual(summary.callCount, 0)
    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
    XCTAssertEqual(dashboard.fetchEventsCallCount, 1)
    XCTAssertEqual(dashboard.fetchMetricsCallCount, 1)
    XCTAssertEqual(dashboard.fetchInteractionsSinceCallCount, 1)
    XCTAssertEqual(dashboard.fetchSchoolsCallCount, 1)
    XCTAssertNil(sut.coachFollowupTotal)
    XCTAssertNil(sut.coachTotal)
  }

  func testTheSwitchIsReadOnEveryLoad() async {
    var enabled = true
    sut.isSummaryRPCEnabled = { enabled }
    await sut.fetchDashboardData()

    enabled = false
    await sut.fetchDashboardData()

    XCTAssertEqual(summary.callCount, 1)
    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
    XCTAssertNil(sut.coachFollowupTotal)
  }

  // MARK: - Fallback

  func testAnRPCFailureRunsTheSamePerTableReadsForThatLoad() async {
    summary.result = .failure(URLError(.notConnectedToInternet))
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(summary.callCount, 1)
    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
    XCTAssertEqual(dashboard.fetchEventsCallCount, 1)
    XCTAssertEqual(dashboard.fetchMetricsCallCount, 1)
    XCTAssertEqual(dashboard.fetchInteractionsSinceCallCount, 1)
    XCTAssertEqual(dashboard.fetchSchoolsCallCount, 1)
    XCTAssertFalse(sut.statsLoadFailed)
    XCTAssertNil(sut.errorMessage)
    XCTAssertNotNil(sut.stats)
  }

  func testADecodeFailureFallsBackToo() async {
    summary.result = .failure(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "x")))
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
    XCTAssertEqual(reported.count, 1)
  }

  func testAFailureIsReportedOnceEvenWhenEveryLoadFails() async {
    summary.result = .failure(URLError(.badServerResponse))
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()
    await sut.fetchDashboardData()

    XCTAssertEqual(summary.callCount, 2)
    XCTAssertEqual(dashboard.fetchStatsCallCount, 2)
    XCTAssertEqual(reported.count, 1)
  }

  func testTheFallbackPathStillSurfacesAStatsFailure() async {
    summary.result = .failure(URLError(.badServerResponse))
    dashboard.shouldThrowFetchStats = true
    sut.isSummaryRPCEnabled = { true }

    await sut.fetchDashboardData()

    XCTAssertTrue(sut.statsLoadFailed)
  }

  // MARK: - Helpers

  private func signIn() async {
    auth.setMockUser(
      User(
        id: "user-1", email: "u@example.com", emailConfirmedAt: "2024-01-01T00:00:00Z", fullName: nil,
        createdAt: "2024-01-01T00:00:00Z", updatedAt: "2024-01-01T00:00:00Z", role: nil, dateOfBirth: nil
      )
    )
    familyService.stubbedFamilyUnit = FamilyUnit(
      id: "family-1", createdByUserId: "user-1", familyName: "Test", familyCode: "FAM-1",
      codeGeneratedAt: "2024-01-01T00:00:00Z", createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z", homeLatitude: nil, homeLongitude: nil
    )
    familyService.stubbedCurrentMember = FamilyMember(
      id: "member-1", userId: "user-1", familyUnitId: "family-1", role: "player",
      addedAt: "2024-01-01T00:00:00Z", user: nil
    )
    await familyManager.loadFamilyData()
  }
}

private final class TestClock: @unchecked Sendable {
  var now = Date(timeIntervalSince1970: 1_800_000_000)
}
