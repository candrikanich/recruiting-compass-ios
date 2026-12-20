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
  private var sut: DashboardViewModel!

  override func setUp() async throws {
    try await super.setUp()
    auth = MockAuthManager()
    dashboard = MockDashboardService()
    familyService = MockFamilyService()
    preferences = MockPreferenceService()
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
      summaryService: MockDashboardSummaryService(),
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

  func test_performance_emptyDataAndError() async {
    await sut.fetchMetrics()
    XCTAssertTrue(sut.isWidgetEmpty(.performance))
    dashboard.shouldThrowFetchMetrics = true
    await sut.fetchMetrics()
    XCTAssertFalse(sut.isWidgetEmpty(.performance))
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

  func test_coachFollowup_noSchools_isEmpty() async {
    await sut.fetchCoachesFollowup()
    XCTAssertTrue(sut.isWidgetEmpty(.coachFollowup))
  }

  func test_interactionTrends_noInteractionsEver_isEmpty() async {
    await sut.fetchInteractionTrends()
    XCTAssertTrue(sut.isWidgetEmpty(.interactionTrends))
  }

  func test_atAGlance_followsTheStats() async {
    XCTAssertFalse(sut.isWidgetEmpty(.atAGlance), "no stats yet: loading")
    dashboard.stubbedStats = DashboardStats(
      coachCount: 0, schoolCount: 0, interactionCount: 0, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil
    )
    await sut.fetchDashboardData()
    XCTAssertTrue(sut.isWidgetEmpty(.atAGlance))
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
