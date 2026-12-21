import XCTest
@testable import TheRecruitingCompass

/// ios#426: what the dashboard view model reports as empty (and so hides) per widget state.
@MainActor
final class DashboardViewModelEmptyWidgetsTests: XCTestCase {
  nonisolated deinit {}
  private var auth: MockAuthManager!
  private var dashboard: MockDashboardService!
  private var familyService: MockFamilyService!
  private var preferences: MockPreferenceService!
  private var familyManager: FamilyManager!
  private var summary: MockDashboardSummaryService!
  private var sut: DashboardViewModel!

  override func setUp() async throws {
    try await super.setUp()
    auth = MockAuthManager()
    dashboard = MockDashboardService()
    familyService = MockFamilyService()
    preferences = MockPreferenceService()
    summary = MockDashboardSummaryService()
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
      summaryErrorReporter: { _ in }
    )
    await signIn()
  }

  override func tearDown() async throws {
    sut = nil
    familyManager = nil
    try await super.tearDown()
  }

  // MARK: - Per widget: empty, loaded with data, error, loading

  func test_events_loadedWithNothing_isEmpty() async {
    dashboard.stubbedEvents = []
    await sut.fetchEvents()
    XCTAssertTrue(sut.isWidgetEmpty(.upcomingEvents))
  }

  func test_events_loadedWithData_isNotEmpty() async {
    dashboard.stubbedEvents = [FullEvent.mock()]
    await sut.fetchEvents()
    XCTAssertFalse(sut.isWidgetEmpty(.upcomingEvents))
  }

  func test_events_error_isNotEmpty() async {
    dashboard.shouldThrowFetchEvents = true
    await sut.fetchEvents()
    XCTAssertFalse(sut.isWidgetEmpty(.upcomingEvents), "a failed read is shown, never hidden as empty")
  }

  func test_events_beforeLoad_isNotEmpty() {
    XCTAssertFalse(sut.isWidgetEmpty(.upcomingEvents))
  }

  func test_events_errorAfterAnEmptyLoad_flipsBackToNotEmpty() async {
    await sut.fetchEvents()
    dashboard.shouldThrowFetchEvents = true
    await sut.fetchEvents()
    XCTAssertFalse(sut.isWidgetEmpty(.upcomingEvents))
  }

  func test_actionItems_emptyDataPendingAndError() async {
    await sut.fetchSuggestions()
    XCTAssertTrue(sut.isWidgetEmpty(.actionItems))

    dashboard.stubbedSuggestionsPendingCount = 2
    await sut.fetchSuggestions()
    XCTAssertFalse(sut.isWidgetEmpty(.actionItems), "queued suggestions still count as action items")

    dashboard.stubbedSuggestionsPendingCount = 0
    dashboard.shouldThrowFetchSuggestions = true
    await sut.fetchSuggestions()
    XCTAssertFalse(sut.isWidgetEmpty(.actionItems))
  }

  func test_performance_empty_data_error() async {
    await sut.fetchMetrics()
    XCTAssertTrue(sut.isWidgetEmpty(.performance), "empty")

    dashboard.stubbedMetrics = [Self.metric]
    await sut.fetchMetrics()
    XCTAssertFalse(sut.isWidgetEmpty(.performance), "loaded with data")

    dashboard.stubbedMetrics = []
    dashboard.shouldThrowFetchMetrics = true
    await sut.fetchMetrics()
    XCTAssertFalse(sut.isWidgetEmpty(.performance), "error")
  }

  func test_coachFollowup_empty_data_error() async {
    await sut.fetchCoachesFollowup()
    XCTAssertTrue(sut.isWidgetEmpty(.coachFollowup), "empty: no schools yet")

    dashboard.stubbedSchools = [School.mock(id: "s1", name: "Alpha U")]
    dashboard.stubbedCoaches = [Coach.mock(id: "c1", firstName: "Pat", lastName: "Lee")]
    await sut.fetchCoachesFollowup()
    XCTAssertFalse(sut.coachesNeedingFollowup.isEmpty, "precondition: this coach needs a follow-up")
    XCTAssertFalse(sut.isWidgetEmpty(.coachFollowup), "loaded with data")

    dashboard.shouldThrowFetchSchools = true
    await sut.fetchCoachesFollowup()
    XCTAssertFalse(sut.isWidgetEmpty(.coachFollowup), "error: a failed read is not 'caught up'")
  }

  func test_coachFollowup_errorBeforeAnyLoad_isNotEmpty() async {
    dashboard.shouldThrowFetchSchools = true
    await sut.fetchCoachesFollowup()
    XCTAssertFalse(sut.isWidgetEmpty(.coachFollowup))
  }

  func test_interactionTrends_empty_data_olderOnly_error() async {
    await sut.fetchInteractionTrends()
    XCTAssertTrue(sut.isWidgetEmpty(.interactionTrends), "empty: no interaction ever")

    dashboard.stubbedInteractions = [Self.interaction(on: ISO8601DateFormatter().string(from: .now))]
    await sut.fetchInteractionTrends()
    XCTAssertFalse(sut.interactionTrends.isEmpty, "precondition: a recent interaction makes trends")
    XCTAssertFalse(sut.isWidgetEmpty(.interactionTrends), "loaded with data")
  }

  func test_interactionTrends_onlyAnOldInteraction_stillShowsLastOne() async {
    dashboard.stubbedInteractions = [Self.interaction(on: "2020-01-01T00:00:00Z")]
    await sut.fetchInteractionTrends()
    XCTAssertTrue(sut.interactionTrends.isEmpty, "precondition: nothing in the 30-day window")
    XCTAssertNotNil(sut.interactionTrendsLastDate, "precondition: but there is a last interaction")
    XCTAssertFalse(sut.isWidgetEmpty(.interactionTrends), "its 'Last one' line is still something to show")
  }

  func test_interactionTrends_error_isNotEmpty() async {
    await sut.fetchInteractionTrends()
    dashboard.shouldThrowFetchInteractions = true
    await sut.fetchInteractionTrends()
    XCTAssertFalse(sut.isWidgetEmpty(.interactionTrends), "error after an empty load")
  }

  func test_interactionTrends_errorBeforeAnyLoad_isNotEmpty() async {
    dashboard.shouldThrowFetchInteractions = true
    await sut.fetchInteractionTrends()
    XCTAssertFalse(sut.isWidgetEmpty(.interactionTrends))
  }

  func test_atAGlance_loading_empty_data_error() async {
    XCTAssertFalse(sut.isWidgetEmpty(.atAGlance), "loading: no stats yet")

    dashboard.stubbedStats = DashboardStats(
      coachCount: 0, schoolCount: 0, interactionCount: 0, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil
    )
    await sut.fetchDashboardData()
    XCTAssertTrue(sut.isWidgetEmpty(.atAGlance), "empty")

    dashboard.stubbedStats = DashboardStats(
      coachCount: 1, schoolCount: 1, interactionCount: 1, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil
    )
    await sut.fetchDashboardData()
    XCTAssertFalse(sut.isWidgetEmpty(.atAGlance), "loaded with data")
  }

  func test_atAGlance_statsError_isNotEmpty() async {
    dashboard.shouldThrowFetchStats = true
    await sut.fetchDashboardData()
    XCTAssertTrue(sut.statsLoadFailed)
    XCTAssertFalse(sut.isWidgetEmpty(.atAGlance), "a failed stats read is not an empty account")
  }

  // MARK: - Summary RPC path marks the same widgets

  func test_summaryPath_emptyBody_marksTheFourBodyWidgetsLoadedAndEmpty() async {
    summary.result = .success(DashboardSummaryFixtures.decode(DashboardSummaryFixtures.noPlayerJSON))
    sut.isSummaryRPCEnabled = { true }
    await sut.fetchDashboardData()

    for id in [DashboardWidgetID.upcomingEvents, .performance, .interactionTrends, .coachFollowup] {
      XCTAssertTrue(sut.isWidgetEmpty(id), "\(id) loaded empty from the summary")
    }
  }

  func test_summaryPath_bodyWithData_isNotEmpty() async {
    sut.isSummaryRPCEnabled = { true }
    await sut.fetchDashboardData()

    for id in [DashboardWidgetID.upcomingEvents, .performance, .interactionTrends, .coachFollowup] {
      XCTAssertFalse(sut.isWidgetEmpty(id), "\(id) has data in the summary")
    }
  }

  func test_summaryPath_userHiddenWidget_isNotMarkedLoaded() async {
    summary.result = .success(DashboardSummaryFixtures.decode(DashboardSummaryFixtures.noPlayerJSON))
    sut.isSummaryRPCEnabled = { true }
    var visibility = DashboardWidgetVisibility.default
    visibility.widgets.performanceSummary = false
    preferences.stubbedDashboardVisibility = visibility
    await sut.fetchDashboardData()

    XCTAssertNil(sut.widgetLoads[.performance], "hidden by the user: its data was cleared, not loaded")
    XCTAssertEqual(sut.widgetLoads[.upcomingEvents], .loaded)
  }

  // MARK: - Hint condition (issue rule 5: "at least one widget is hidden for being empty")

  func test_hiddenForEmpty_isNonEmptyWhileAnotherWidgetIsFailedOrStillLoading() async {
    dashboard.shouldThrowFetchEvents = true
    await sut.fetchEvents()
    await sut.fetchMetrics()

    XCTAssertEqual(sut.widgetLoads[.upcomingEvents], .failed, "one widget failed")
    XCTAssertNil(sut.widgetLoads[.interactionTrends], "another is still loading")
    XCTAssertEqual(
      sut.widgetsHiddenForEmpty, [.performance],
      "the loaded-empty widget still counts, so the hint has its reason"
    )
  }

  func test_hiddenForEmpty_isEmptyWhenEverythingIsLoadingOrFailed() async {
    XCTAssertTrue(sut.widgetsHiddenForEmpty.isEmpty, "nothing has loaded yet")

    dashboard.shouldThrowFetchEvents = true
    dashboard.shouldThrowFetchMetrics = true
    await sut.fetchEvents()
    await sut.fetchMetrics()

    XCTAssertTrue(sut.widgetsHiddenForEmpty.isEmpty, "failed reads are not hidden, so there is nothing to explain")
  }

  // MARK: - Recent activity and the settings note

  func test_recentActivityFeed_everyPresentation_reportsOnlyWhatItKnows() {
    XCTAssertEqual(ActivityFeedViewModel.Presentation.empty.reportedEmptiness, true)
    XCTAssertEqual(ActivityFeedViewModel.Presentation.content.reportedEmptiness, false)
    XCTAssertNil(ActivityFeedViewModel.Presentation.loading.reportedEmptiness)
    XCTAssertNil(ActivityFeedViewModel.Presentation.failed("x").reportedEmptiness, "a failed feed is never 'empty'")
  }

  func test_settingsNote_isOnlyOnHideableWidgets() {
    for id in DashboardWidgetID.allCases {
      XCTAssertEqual(
        id.shownWhenThereIsDataNote, id.hidesWhenEmpty ? "Shown when there's data" : nil, "\(id)"
      )
    }
  }

  private static let metric = PerformanceMetric(
    id: "m1", userId: "user-1", metricType: MetricType(rawValue: "velocity"), value: 82.5, unit: "mph",
    recordedDate: Date(timeIntervalSince1970: 1_765_000_000), eventId: nil, verified: false, notes: nil,
    createdAt: Date(timeIntervalSince1970: 1_765_000_000), updatedAt: Date(timeIntervalSince1970: 1_765_000_000)
  )

  private static func interaction(on date: String) -> Interaction {
    Interaction(
      id: "i1", type: .email, direction: .outbound, schoolId: nil, coachId: nil, subject: nil, content: nil,
      sentiment: nil, occurredAt: date, loggedBy: "user-1", attachments: nil, familyUnitId: "family-1",
      createdAt: date, updatedAt: date
    )
  }

  func test_recentActivity_reportedEmptyContentAndLoading() {
    XCTAssertFalse(sut.isWidgetEmpty(.recentActivity), "nothing reported yet")
    sut.setRecentActivityEmpty(true)
    XCTAssertTrue(sut.isWidgetEmpty(.recentActivity))
    sut.setRecentActivityEmpty(false)
    XCTAssertFalse(sut.isWidgetEmpty(.recentActivity))
    sut.setRecentActivityEmpty(true)
    sut.setRecentActivityEmpty(nil)
    XCTAssertFalse(sut.isWidgetEmpty(.recentActivity), "loading or failed feed is not empty")
  }

  func test_neverHideWidgets_areNeverEmpty() async {
    await sut.fetchDashboardData()
    XCTAssertFalse(sut.isWidgetEmpty(.quickTasks))
    XCTAssertFalse(sut.isWidgetEmpty(.recruitingCalendar))
  }

  // MARK: - A whole load

  func test_newAccount_afterLoad_hidesEveryEmptyDataWidget() async {
    sut.setRecentActivityEmpty(true)
    await sut.fetchDashboardData()

    XCTAssertEqual(
      sut.widgetsHiddenForEmpty,
      [.actionItems, .coachFollowup, .upcomingEvents, .performance, .interactionTrends, .recentActivity]
    )
  }

  func test_accountWithData_afterLoad_hidesNothing() async {
    dashboard.stubbedSuggestions = [Suggestion(
      id: "s1", ruleType: "r", message: "m", urgency: .medium, actionType: nil, relatedSchoolId: nil,
      dismissed: false, completed: false, pendingSurface: nil, surfacedAt: nil
    )]
    dashboard.stubbedEvents = [FullEvent.mock()]
    sut.setRecentActivityEmpty(false)
    await sut.fetchDashboardData()
    // Coach follow-up, performance and trends need their own rows; the point is the ones with data stay out.
    XCTAssertFalse(sut.widgetsHiddenForEmpty.contains(.actionItems))
    XCTAssertFalse(sut.widgetsHiddenForEmpty.contains(.upcomingEvents))
    XCTAssertFalse(sut.widgetsHiddenForEmpty.contains(.recentActivity))
    XCTAssertFalse(sut.widgetsHiddenForEmpty.contains(.atAGlance))
  }

  func test_userHiddenWidget_isNotCountedAsHiddenForEmpty() async {
    var visibility = DashboardWidgetVisibility.default
    visibility.widgets.eventsSummary = false
    preferences.stubbedDashboardVisibility = visibility
    await sut.fetchDashboardData()

    XCTAssertFalse(sut.widgetsHiddenForEmpty.contains(.upcomingEvents))
    XCTAssertTrue(sut.widgetsHiddenForEmpty.contains(.performance))
  }

  func test_widgetTurnedBackOn_isLoadingAgainNotStaleEmpty() async {
    await sut.fetchDashboardData()
    XCTAssertTrue(sut.isWidgetEmpty(.upcomingEvents))

    sut.widgetVisibility.widgets.eventsSummary = false
    await sut.fetchEventsIfNeeded(false)

    XCTAssertFalse(sut.isWidgetEmpty(.upcomingEvents), "its data was cleared, so don't call it loaded-empty")
  }

  func test_refresh_keepsAnEmptyWidgetHiddenInsteadOfFlickeringBackToLoading() async {
    await sut.fetchDashboardData()
    XCTAssertTrue(sut.isWidgetEmpty(.actionItems))
    let gate = AsyncGate()
    dashboard.fetchGate = gate

    let reload = Task { await sut.fetchDashboardData() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    XCTAssertTrue(sut.isWidgetEmpty(.actionItems), "same family, same data: no flip while reloading")
    gate.open()
    await reload.value
  }

  func test_switchingFamily_forgetsWhatTheLastOneLoadedWhileTheNewOneLoads() async {
    await sut.fetchDashboardData()
    XCTAssertTrue(sut.isWidgetEmpty(.actionItems))
    familyManager.currentMember = FamilyMember(
      id: "member-2", userId: "user-1", familyUnitId: "family-2", role: "player",
      addedAt: "2024-01-01T00:00:00Z", user: nil
    )
    let gate = AsyncGate()
    dashboard.fetchGate = gate

    let reload = Task { await sut.fetchDashboardData() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    XCTAssertFalse(sut.isWidgetEmpty(.actionItems), "the new family's action items are still loading")
    gate.open()
    await reload.value
    XCTAssertTrue(sut.isWidgetEmpty(.actionItems))
  }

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
