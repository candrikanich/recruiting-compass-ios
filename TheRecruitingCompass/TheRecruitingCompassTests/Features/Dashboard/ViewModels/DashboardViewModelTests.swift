import XCTest
@testable import TheRecruitingCompass

@MainActor
final class DashboardViewModelTests: XCTestCase {
  nonisolated deinit {}
  var sut: DashboardViewModel!
  var mockAuthManager: MockAuthManager!
  var mockDashboardService: MockDashboardService!
  var mockTaskStorage: MockQuickTaskStorage!
  var mockFamilyService: MockFamilyService!
  var familyManager: FamilyManager!
  var mockPreferenceService: MockPreferenceService!
  var mockVideoLinksService: MockVideoLinksService!

  override func setUp() {
    super.setUp()
    mockAuthManager = MockAuthManager()
    mockDashboardService = MockDashboardService()
    mockTaskStorage = MockQuickTaskStorage()
    mockFamilyService = MockFamilyService()
    mockPreferenceService = MockPreferenceService()
    mockVideoLinksService = MockVideoLinksService()
    familyManager = FamilyManager(
      familyService: mockFamilyService,
      authManager: mockAuthManager
    )
    sut = DashboardViewModel(
      authManager: mockAuthManager,
      dashboardService: mockDashboardService,
      taskStorage: mockTaskStorage,
      familyManager: familyManager,
      preferenceService: mockPreferenceService,
      videoLinksService: mockVideoLinksService
    )
  }

  override func tearDown() {
    sut = nil
    mockAuthManager = nil
    mockDashboardService = nil
    mockTaskStorage = nil
    mockFamilyService = nil
    familyManager = nil
    mockPreferenceService = nil
    mockVideoLinksService = nil
    super.tearDown()
  }

  // MARK: - Test Helpers

  private func authenticateUser(
    id: String = "test-user-id",
    email: String = "john@example.com"
  ) {
    let user = User(
      id: id,
      email: email,
      emailConfirmedAt: "2024-01-01T00:00:00Z",
      fullName: nil,
      createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z",
      role: nil,
      dateOfBirth: nil
    )
    mockAuthManager.setMockUser(user)
  }

  private func setSession(accessToken: String = "test-access-token-1234567890abcdef") {
    let session = Session(
      accessToken: accessToken,
      tokenType: "bearer",
      expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600,
      refreshToken: "test-refresh-token",
      user: mockAuthManager.user!
    )
    mockAuthManager.setMockSession(session)
  }

  private func makeSuggestion(id: String = "suggestion-1") -> Suggestion {
    Suggestion(
      id: id,
      ruleType: "test-rule",
      message: "Test Suggestion",
      urgency: .medium,
      actionType: nil,
      relatedSchoolId: nil,
      dismissed: false,
      completed: false,
      pendingSurface: nil,
      surfacedAt: "2024-01-01T00:00:00Z"
    )
  }

  private func isoString(daysAgo: Int, from now: Date) -> String {
    let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!
    return ISO8601DateFormatter().string(from: date)
  }

  private func makeInteraction(
    id: String,
    date: String,
    createdAt: String = "2024-01-01T00:00:00Z",
    loggedBy: String = "test-user-id",
    familyUnitId: String = "family-unit-1"
  ) -> Interaction {
    Interaction(
      id: id,
      type: .email,
      direction: .outbound,
      schoolId: nil,
      coachId: nil,
      subject: nil,
      content: nil,
      sentiment: nil,
      occurredAt: date,
      loggedBy: loggedBy,
      attachments: nil,
      familyUnitId: familyUnitId,
      createdAt: createdAt,
      updatedAt: "2024-01-01T00:00:00Z"
    )
  }

  private func makeParentMember() -> FamilyMember {
    FamilyMember(
      id: "parent-member-id",
      userId: "test-user-id",
      familyUnitId: "family-unit-1",
      role: "parent",
      addedAt: "2024-01-01T00:00:00Z",
      user: nil
    )
  }

  private func makeAthleteMember(
    id: String = "athlete-member-id",
    userId: String = "athlete-user-id"
  ) -> FamilyMember {
    FamilyMember(
      id: id,
      userId: userId,
      familyUnitId: "family-unit-1",
      role: "player",
      addedAt: "2024-01-01T00:00:00Z",
      user: FamilyMemberUser(id: userId, email: "alex@example.com", fullName: "Alex Doe", role: "player")
    )
  }

  private func setupFamilyContext(userId: String = "test-user-id", role: String = "parent") {
    let familyUnit = FamilyUnit(
      id: "family-unit-1",
      createdByUserId: userId,
      familyName: "Test Family",
      familyCode: "FAM-123",
      codeGeneratedAt: "2024-01-01T00:00:00Z",
      createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z",
      homeLatitude: nil,
      homeLongitude: nil
    )
    mockFamilyService.stubbedFamilyUnit = familyUnit

    let currentMember = FamilyMember(
      id: "\(role)-member-id",
      userId: userId,
      familyUnitId: "family-unit-1",
      role: role,
      addedAt: "2024-01-01T00:00:00Z",
      user: nil
    )
    mockFamilyService.stubbedCurrentMember = currentMember
  }

  // MARK: - Initialization Tests

  func testInitialState() {
    XCTAssertNil(sut.stats)
    XCTAssertTrue(sut.quickTasks.isEmpty)
    XCTAssertTrue(sut.suggestions.isEmpty)
    XCTAssertTrue(sut.events.isEmpty)
    // Note: activities property removed - now using RecentActivityWidget with ActivityFeedViewModel
    XCTAssertTrue(sut.metrics.isEmpty)
    XCTAssertTrue(sut.interactionTrends.isEmpty)
    XCTAssertFalse(sut.isLoading)
    XCTAssertFalse(sut.isLoggingOut)
    XCTAssertNil(sut.errorMessage)
    XCTAssertNil(sut.logoutErrorMessage)
    XCTAssertNil(sut.lastUpdated)
  }

  func testInitialStateIsEmpty() {
    XCTAssertTrue(sut.isEmpty)
  }

  // MARK: - Computed Properties Tests

  func testUserEmailReturnsEmail() {
    authenticateUser(email: "test@example.com")

    XCTAssertEqual(sut.userEmail, "test@example.com")
  }

  func testUserEmailReturnsUnknownWhenNoUser() {
    XCTAssertEqual(sut.userEmail, "Unknown")
  }

  func testUserFirstNameExtractsFromEmail() {
    authenticateUser(email: "john@example.com")

    XCTAssertEqual(sut.userFirstName, "John")
  }

  func testUserFirstNameReturnsUserWhenNoUser() {
    XCTAssertEqual(sut.userFirstName, "User")
  }

  func testIsEmptyReturnsFalseWithNonZeroStats() {
    sut.stats = DashboardStats(
      coachCount: 1,
      schoolCount: 0,
      interactionCount: 0,
      totalOffers: 0,
      acceptedOffers: 0,
      acceptanceRate: nil
    )

    XCTAssertFalse(sut.isEmpty)
  }

  func testIsEmptyReturnsTrueWithAllZeroStats() {
    sut.stats = DashboardStats(
      coachCount: 0,
      schoolCount: 0,
      interactionCount: 0,
      totalOffers: 0,
      acceptedOffers: 0,
      acceptanceRate: nil
    )

    XCTAssertTrue(sut.isEmpty)
  }

  // MARK: - Token Display Tests

  func testTruncatedSessionTokenShowsPrefix() {
    authenticateUser()
    setSession(accessToken: "abcdefghijklmnopqrstuvwxyz123456")

    let result = sut.truncatedSessionToken
    XCTAssertEqual(result, "abcdefghijklmnopqrst...")
  }

  func testTruncatedSessionTokenShortToken() {
    authenticateUser()
    setSession(accessToken: "short")

    let result = sut.truncatedSessionToken
    XCTAssertEqual(result, "short...")
  }

  func testTruncatedSessionTokenNoSession() {
    XCTAssertEqual(sut.truncatedSessionToken, "No session")
  }

  // MARK: - Fetch Dashboard Data Tests

  func testFetchDashboardDataSuccess() async {
    authenticateUser()
    await loadFamilyContext()

    await sut.fetchDashboardData()

    XCTAssertNotNil(sut.stats)
    XCTAssertEqual(sut.stats?.coachCount, 5)
    XCTAssertEqual(sut.stats?.schoolCount, 10)
    XCTAssertNotNil(sut.lastUpdated)
    XCTAssertFalse(sut.isLoading)
    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(mockDashboardService.fetchStatsCallCount, 1)
  }

  func testFetchDashboardDataSetsErrorOnFailure() async {
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.shouldThrowFetchStats = true

    await sut.fetchDashboardData()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertTrue(sut.errorMessage?.contains("Failed to load dashboard") ?? false)
    XCTAssertFalse(sut.isLoading)
  }

  func testFetchDashboardDataGuardsUnauthenticated() async {
    await sut.fetchDashboardData()

    XCTAssertEqual(sut.errorMessage, "User not authenticated")
    XCTAssertEqual(mockDashboardService.fetchStatsCallCount, 0)
  }

  func testFetchDashboardDataUsesSelectedAthleteId() async {
    authenticateUser()
    let parent = makeParentMember()
    mockFamilyService.stubbedCurrentMember = parent
    mockFamilyService.stubbedFamilyMembers = [parent, makeAthleteMember()]
    await familyManager.loadFamilyData()
    familyManager.selectedAthleteId = "athlete-member-id"

    await sut.fetchDashboardData()

    // Dashboard queries the SELECTED ATHLETE's user_id (offers/events/metrics are
    // owned by the athlete), resolved via familyManager.selectedAthlete.userId —
    // not the family_members row id held in selectedAthleteId.
    XCTAssertEqual(mockDashboardService.lastFetchStatsUserId, "athlete-user-id")
    XCTAssertEqual(mockDashboardService.lastFetchStatsFamilyUnitId, "family-unit-1")
  }

  func testFetchDashboardData_DefaultVisibility_LoadsWidgetPayloads() async {
    authenticateUser()
    await loadFamilyContext()

    await sut.fetchDashboardData()

    XCTAssertEqual(mockDashboardService.fetchSuggestionsCallCount, 1)
    XCTAssertEqual(mockDashboardService.fetchEventsCallCount, 1)
    XCTAssertEqual(mockDashboardService.fetchMetricsCallCount, 1)
    XCTAssertEqual(mockDashboardService.fetchInteractionsSinceCallCount, 1)
    // Follow-up loads schools; coaches are skipped when the school list is empty.
    XCTAssertEqual(mockDashboardService.fetchSchoolsCallCount, 1)
    XCTAssertEqual(mockDashboardService.fetchCoachesCallCount, 0)
  }

  func testFetchDashboardData_HiddenWidgets_SkipNetwork() async {
    authenticateUser()
    await loadFamilyContext()
    mockPreferenceService.stubbedDashboardVisibility = Self.hiddenWidgetsVisibility()

    await sut.fetchDashboardData()

    XCTAssertEqual(mockDashboardService.fetchStatsCallCount, 1)
    XCTAssertEqual(mockDashboardService.fetchSuggestionsCallCount, 0)
    XCTAssertEqual(mockDashboardService.fetchEventsCallCount, 0)
    XCTAssertEqual(mockDashboardService.fetchMetricsCallCount, 0)
    XCTAssertEqual(mockDashboardService.fetchInteractionsSinceCallCount, 0)
    XCTAssertEqual(mockDashboardService.fetchSchoolsCallCount, 0)
    XCTAssertEqual(mockDashboardService.fetchCoachesCallCount, 0)
    XCTAssertTrue(sut.suggestions.isEmpty)
    XCTAssertTrue(sut.events.isEmpty)
    XCTAssertTrue(sut.metrics.isEmpty)
    XCTAssertTrue(sut.interactionTrends.isEmpty)
    XCTAssertTrue(sut.coachesNeedingFollowup.isEmpty)
    XCTAssertTrue(sut.allCoaches.isEmpty)
    XCTAssertTrue(sut.allSchools.isEmpty)
  }

  func testFetchDashboardData_HidesFollowupOnly_StillLoadsOtherWidgets() async {
    authenticateUser()
    await loadFamilyContext()
    var visibility = DashboardWidgetVisibility.default
    visibility.widgets.coachFollowupWidget = false
    mockPreferenceService.stubbedDashboardVisibility = visibility

    await sut.fetchDashboardData()

    XCTAssertEqual(mockDashboardService.fetchSchoolsCallCount, 0)
    XCTAssertEqual(mockDashboardService.fetchCoachesCallCount, 0)
    XCTAssertEqual(mockDashboardService.fetchEventsCallCount, 1)
    XCTAssertEqual(mockDashboardService.fetchSuggestionsCallCount, 1)
    XCTAssertTrue(sut.coachesNeedingFollowup.isEmpty)
    XCTAssertTrue(sut.allCoaches.isEmpty)
  }

  func testFetchDashboardData_CoachesFollowup_PopulatesAllCoachesAlongsideFilteredList() async {
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.stubbedSchools = [
      School(
        id: "s1", userId: "test-user-id", name: "State U", location: nil, city: nil, state: nil,
        division: nil, conference: nil, ranking: nil, isFavorite: false, website: nil,
        faviconUrl: nil, twitterHandle: nil, instagramHandle: nil, ncaaId: nil,
        status: "interested", statusChangedAt: nil, notes: nil, pros: [], cons: [],
        offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil,
        coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil,
        successMetrics: nil, familyUnitId: "family-unit-1", createdBy: nil, updatedBy: nil,
        createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z"
      )
    ]
    mockDashboardService.stubbedCoaches = [
      Coach(id: "c1", firstName: "Pat", lastName: "Rivera", schoolId: "s1", lastContactDate: nil,
            createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z"),
      Coach(id: "c2", firstName: "Sam", lastName: "Lee", schoolId: "s1",
            lastContactDate: ISO8601DateFormatter().string(from: Date.now),
            createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z")
    ]

    await sut.fetchDashboardData()

    // allCoaches carries the full fetched list; coachesNeedingFollowup stays the
    // stale-filtered subset — the widget needs both to tell "no coaches" from "caught up."
    XCTAssertEqual(sut.allCoaches.count, 2)
    XCTAssertEqual(sut.coachesNeedingFollowup.map(\.id), ["c1"])
  }

  private static func hiddenWidgetsVisibility() -> DashboardWidgetVisibility {
    var visibility = DashboardWidgetVisibility.default
    visibility.widgets.actionItems = false
    visibility.widgets.quickTasks = false
    visibility.widgets.atAGlanceSummary = false
    visibility.widgets.interactionTrendChart = false
    visibility.widgets.eventsSummary = false
    visibility.widgets.performanceSummary = false
    visibility.widgets.recentActivity = false
    visibility.widgets.recruitingCalendar = false
    visibility.widgets.coachFollowupWidget = false
    return visibility
  }

  // MARK: - Quick Task CRUD Tests

  func testAddTaskAppendsAndSaves() {
    authenticateUser()

    sut.addTask("Buy groceries")

    XCTAssertEqual(sut.quickTasks.count, 1)
    XCTAssertEqual(sut.quickTasks.first?.text, "Buy groceries")
    XCTAssertFalse(sut.quickTasks.first?.isCompleted ?? true)
    XCTAssertEqual(mockTaskStorage.saveTasksCallCount, 1)
  }

  func testToggleTaskCompletionTogglesState() {
    authenticateUser()
    sut.addTask("Test task")
    let taskId = sut.quickTasks.first!.id

    XCTAssertFalse(sut.quickTasks.first!.isCompleted)

    sut.toggleTaskCompletion(taskId)

    XCTAssertTrue(sut.quickTasks.first!.isCompleted)
  }

  func testDeleteTaskRemovesFromList() {
    authenticateUser()
    sut.addTask("Task 1")
    sut.addTask("Task 2")
    let taskIdToDelete = sut.quickTasks.first { $0.text == "Task 1" }!.id

    sut.deleteTask(taskIdToDelete)

    XCTAssertEqual(sut.quickTasks.count, 1)
    XCTAssertEqual(sut.quickTasks.first?.text, "Task 2")
  }

  func testClearCompletedTasksRemovesOnlyCompleted() {
    authenticateUser()
    sut.addTask("Incomplete task")
    sut.addTask("Completed task")
    let completedId = sut.quickTasks.first { $0.text == "Completed task" }!.id
    sut.toggleTaskCompletion(completedId)

    sut.clearCompletedTasks()

    XCTAssertEqual(sut.quickTasks.count, 1)
    XCTAssertEqual(sut.quickTasks.first?.text, "Incomplete task")
  }

  func testLoadQuickTasksSetsErrorOnStorageFailure() {
    authenticateUser()
    mockTaskStorage.shouldThrowOnLoad = true

    sut.loadQuickTasks()

    XCTAssertNotNil(sut.errorMessage)
    XCTAssertTrue(sut.errorMessage?.contains("Failed to load tasks") ?? false)
  }

  // MARK: - Parent Preview Mode Tests

  func testIsParentPreviewModeReflectsFamilyManager() {
    XCTAssertFalse(sut.isParentPreviewMode)

    let parent = makeParentMember()
    familyManager.currentMember = parent
    familyManager.selectedAthleteId = "athlete-id"

    XCTAssertTrue(sut.isParentPreviewMode)
  }

  func testExitParentPreviewClearsSelection() {
    let parent = makeParentMember()
    familyManager.currentMember = parent
    familyManager.selectedAthleteId = "athlete-id"

    sut.exitParentPreview()

    XCTAssertNil(familyManager.selectedAthleteId)
  }

  // MARK: - Suggestions Tests

  func testDismissSuggestionRemovesFromList() async {
    let suggestion1 = makeSuggestion(id: "s1")
    let suggestion2 = makeSuggestion(id: "s2")
    sut.suggestions = [suggestion1, suggestion2]

    await sut.dismissSuggestion("s1")

    XCTAssertEqual(sut.suggestions.count, 1)
    XCTAssertEqual(sut.suggestions.first?.id, "s2")
    XCTAssertEqual(mockDashboardService.dismissSuggestionCallCount, 1)
    XCTAssertEqual(mockDashboardService.lastDismissedSuggestionId, "s1")
  }

  func testDismissSuggestionSetsErrorOnFailure() async {
    let suggestion = makeSuggestion(id: "s1")
    sut.suggestions = [suggestion]
    mockDashboardService.shouldThrowDismissSuggestion = true

    await sut.dismissSuggestion("s1")

    XCTAssertEqual(sut.errorMessage, "Failed to dismiss suggestion")
    XCTAssertEqual(sut.suggestions.count, 1)
  }

  // MARK: - Complete Suggestion Tests

  func testCompleteSuggestionCallsService() async {
    let suggestionId = "test-suggestion-id"

    await sut.completeSuggestion(suggestionId)

    XCTAssertEqual(mockDashboardService.completeSuggestionCallCount, 1)
    XCTAssertEqual(mockDashboardService.lastCompletedSuggestionId, suggestionId)
  }

  func testCompleteSuggestionRemovesSuggestionFromList() async {
    let suggestion = Suggestion(
      id: "test-id",
      ruleType: "test",
      message: "Test",
      urgency: .high,
      actionType: nil,
      relatedSchoolId: nil,
      dismissed: false,
      completed: false,
      pendingSurface: nil,
      surfacedAt: "2026-02-01T12:00:00Z"
    )
    sut.suggestions = [suggestion]

    await sut.completeSuggestion(suggestion.id)

    XCTAssertTrue(sut.suggestions.isEmpty)
  }

  func testCompleteSuggestionSetsErrorOnFailure() async {
    mockDashboardService.shouldThrowCompleteSuggestion = true

    await sut.completeSuggestion("any-id")

    XCTAssertEqual(sut.errorMessage, "Failed to complete suggestion")
  }

  // MARK: - Interaction Trends Tests

  func testFetchInteractionTrendsGroupsByDateAndSorts() async {
    authenticateUser()
    await loadFamilyContext()
    let now = Date()
    mockDashboardService.stubbedInteractions = [
      makeInteraction(id: "i1", date: isoString(daysAgo: 1, from: now)),
      makeInteraction(id: "i2", date: isoString(daysAgo: 1, from: now)),
      makeInteraction(id: "i3", date: isoString(daysAgo: 0, from: now)),
      makeInteraction(id: "i4", date: isoString(daysAgo: 2, from: now))
    ]

    await sut.fetchInteractionTrends()

    XCTAssertEqual(sut.interactionTrends.map(\.count), [1, 2, 1])
    XCTAssertEqual(sut.interactionTrends.map(\.id), sut.interactionTrends.map(\.id).sorted())
  }

  func testFetchInteractionTrendsExcludesInteractionsOlderThanThirtyDays() async {
    authenticateUser()
    await loadFamilyContext()
    let now = Date()
    mockDashboardService.stubbedInteractions = [
      makeInteraction(id: "recent", date: isoString(daysAgo: 3, from: now)),
      makeInteraction(id: "stale", date: isoString(daysAgo: 90, from: now))
    ]

    await sut.fetchInteractionTrends()

    XCTAssertEqual(sut.interactionTrends.map(\.count).reduce(0, +), 1)
  }

  func testFetchInteractionTrendsOnlyStaleInteractionsSetsLastDate() async {
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.stubbedInteractions = [makeInteraction(id: "stale", date: "2024-01-15T10:00:00Z")]

    await sut.fetchInteractionTrends()

    XCTAssertTrue(sut.interactionTrends.isEmpty)
    XCTAssertEqual(sut.interactionTrendsLastDate, ISO8601DateFormatter().date(from: "2024-01-15T10:00:00Z"))
  }

  func testFetchInteractionTrendsLastDateIgnoresBackdatedRecentlyCreatedRow() async {
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.stubbedInteractions = [
      // Logged recently but backdated: newest by created_at, oldest by occurred_at.
      makeInteraction(id: "backdated", date: "2024-01-15T10:00:00Z", createdAt: "2026-10-05T10:00:00Z"),
      makeInteraction(id: "latest", date: "2024-06-01T10:00:00Z", createdAt: "2024-06-02T10:00:00Z")
    ]

    await sut.fetchInteractionTrends()

    XCTAssertTrue(sut.interactionTrends.isEmpty)
    XCTAssertEqual(sut.interactionTrendsLastDate, ISO8601DateFormatter().date(from: "2024-06-01T10:00:00Z"))
    XCTAssertEqual(mockDashboardService.fetchLatestInteractionCallCount, 1)
  }

  func testFetchInteractionTrendsSkipsLatestLookupWhenWindowHasData() async {
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.stubbedInteractions = [makeInteraction(id: "recent", date: isoString(daysAgo: 1, from: Date()))]

    await sut.fetchInteractionTrends()

    XCTAssertEqual(mockDashboardService.fetchLatestInteractionCallCount, 0)
  }

  func testFetchInteractionTrendsNoInteractionsLeavesLastDateNil() async {
    authenticateUser()
    await loadFamilyContext()

    await sut.fetchInteractionTrends()

    XCTAssertTrue(sut.interactionTrends.isEmpty)
    XCTAssertNil(sut.interactionTrendsLastDate)
  }

  func testFetchInteractionTrendsRequestsDateFilteredWindow() async {
    authenticateUser()
    await loadFamilyContext()

    await sut.fetchInteractionTrends()

    XCTAssertEqual(mockDashboardService.fetchInteractionsSinceCallCount, 1)
  }

  // MARK: - Logout Tests

  func testLogoutSuccess() async {
    authenticateUser()

    await sut.logout()

    XCTAssertEqual(mockAuthManager.logoutCallCount, 1)
    XCTAssertFalse(sut.isLoggingOut)
    XCTAssertNil(sut.logoutErrorMessage)
  }

  func testLogoutFailureSetsError() async {
    authenticateUser()
    mockAuthManager.shouldThrowLogoutError = true

    await sut.logout()

    XCTAssertEqual(mockAuthManager.logoutCallCount, 1)
    XCTAssertEqual(sut.logoutErrorMessage, "Failed to log out. Please try again.")
    XCTAssertFalse(sut.isLoggingOut)
  }

  // MARK: - Selected Athlete Name Tests

  func testSelectedAthleteNameReturnsAthleteWhenNone() {
    XCTAssertEqual(sut.selectedAthleteName, "Athlete")
  }

  func testSelectedAthleteNameReturnsFullName() {
    let athlete = makeAthleteMember()
    familyManager.familyMembers = [athlete]
    familyManager.selectedAthleteId = athlete.id

    XCTAssertEqual(sut.selectedAthleteName, "Alex Doe")
  }

  // MARK: - At-a-Glance Computed Properties Tests

  func testSchoolsWithOffersPercentageWhenNoSchools() async {
    // Given: stats with 0 schools
    authenticateUser()
    let stats = DashboardStats(
      coachCount: 5,
      schoolCount: 0,
      interactionCount: 10,
      totalOffers: 2,
      acceptedOffers: 1,
      acceptanceRate: nil
    )
    mockDashboardService.stubbedStats = stats

    // When
    await sut.fetchDashboardData()

    // Then
    XCTAssertEqual(sut.schoolsWithOffersPercentage, "0%")
  }

  func testSchoolsWithOffersPercentageCalculatesCorrectly() async {
    // Given: stats with schools and offers
    authenticateUser()
    await loadFamilyContext()
    let stats = DashboardStats(
      coachCount: 5,
      schoolCount: 10,
      interactionCount: 20,
      totalOffers: 5,
      acceptedOffers: 1,
      acceptanceRate: nil,
      schoolsWithOffers: 3
    )
    mockDashboardService.stubbedStats = stats

    // When
    await sut.fetchDashboardData()

    // Then: 3 distinct schools with offers / 10 schools = 30% (not driven by the 5 offer rows)
    let percentage = sut.schoolsWithOffersPercentage
    XCTAssertTrue(percentage.hasSuffix("%"))
    XCTAssertEqual(percentage, "30%")
    XCTAssertEqual(sut.schoolsWithOffers, 3)
  }

  func testSchoolsWithOffersClampedToSchoolCount() async {
    // Given: more distinct offer-schools than tracked schools (orphan offers)
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.stubbedStats = DashboardStats(
      coachCount: 0, schoolCount: 2, interactionCount: 0, totalOffers: 4,
      acceptedOffers: 0, acceptanceRate: nil, schoolsWithOffers: 4
    )

    // When
    await sut.fetchDashboardData()

    // Then: clamped so it never exceeds 100%
    XCTAssertEqual(sut.schoolsWithOffers, 2)
    XCTAssertEqual(sut.schoolsWithOffersPercentage, "100%")
  }

  func testInteractionsThisMonthReadsScopedStat() async {
    // Given: all-time count differs from this-month count
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.stubbedStats = DashboardStats(
      coachCount: 0, schoolCount: 1, interactionCount: 50, totalOffers: 0,
      acceptedOffers: 0, acceptanceRate: nil, interactionsThisMonth: 7
    )

    // When
    await sut.fetchDashboardData()

    // Then: card uses the month-scoped stat, not the all-time interactionCount
    XCTAssertEqual(sut.interactionsThisMonth, 7)
  }

  func testSchoolsWithOffersPercentageWhenNoOffers() async {
    // Given: stats with schools but no offers
    authenticateUser()
    let stats = DashboardStats(
      coachCount: 5,
      schoolCount: 10,
      interactionCount: 20,
      totalOffers: 0,
      acceptedOffers: 0,
      acceptanceRate: nil
    )
    mockDashboardService.stubbedStats = stats

    // When
    await sut.fetchDashboardData()

    // Then
    XCTAssertEqual(sut.schoolsWithOffersPercentage, "0%")
  }

  func testDaysUntilGraduationFormattedWhenNil() async {
    // Given: no graduation year loaded
    sut.graduationYear = nil

    // Then
    XCTAssertEqual(sut.daysUntilGraduationFormatted, "--")
  }

  func testDaysUntilGraduationFormattedWhenSet() async {
    // Given: a future graduation year
    let futureYear = Calendar.current.component(.year, from: Date.now) + 2
    sut.graduationYear = futureYear

    // Then: matches the shared helper's real countdown, not a placeholder
    let expected = GradeLevelHelper.daysUntilGraduation(graduationYear: futureYear)
    XCTAssertNotNil(expected)
    XCTAssertEqual(sut.daysUntilGraduationFormatted, "\(expected!)")
    XCTAssertNotEqual(sut.daysUntilGraduationFormatted, "--")
  }

  func testDaysUntilGraduationFormattedWhenGraduationPassed() async {
    // Given: a graduation year already in the past
    sut.graduationYear = Calendar.current.component(.year, from: Date.now) - 1

    // Then: no negative countdown — shows "--"
    XCTAssertEqual(sut.daysUntilGraduationFormatted, "--")
  }

  // Note: testInteractionsThisMonthFiltersCorrectly removed - tested deprecated Activity type
  // Now using ActivityFeedViewModel with ActivityEvent instead

  // MARK: - Athlete Sport/Gender Tests

  func testFetchDashboardDataLoadsAthleteSportAndGender() async {
    authenticateUser()
    await loadFamilyContext()
    mockPreferenceService.stubbedPlayerDetails = PlayerDetails(
      primarySport: "Softball",
      gender: "female"
    )

    await sut.fetchDashboardData()

    XCTAssertEqual(sut.athleteSport, "Softball")
    XCTAssertEqual(sut.athleteGender, "female")
  }

  func testFetchDashboardDataLeavesSportAndGenderNilOnPreferenceFetchFailure() async {
    authenticateUser()
    await loadFamilyContext()
    mockPreferenceService.errorToThrow = NSError(domain: "test", code: 1)

    await sut.fetchDashboardData()

    XCTAssertNil(sut.athleteSport)
    XCTAssertNil(sut.athleteGender)
    // Rest of the dashboard still loads — preference failure doesn't propagate.
    XCTAssertNotNil(sut.stats)
    XCTAssertNil(sut.errorMessage)
  }

  // MARK: - Highlight Video Completeness Tests

  func testFetchDashboardDataIncludesHighlightVideoInCompletenessWhenLinksExist() async {
    authenticateUser()
    await loadFamilyContext()
    mockPreferenceService.stubbedPlayerDetails = PlayerDetails(graduationYear: 2028)
    mockVideoLinksService.links = [
      VideoLink(
        id: "link-1", userId: "test-user-id", familyUnitId: nil,
        platform: .hudl, url: "https://hudl.com/video", title: nil, position: 0,
        healthStatus: .unknown, lastHealthCheck: nil, createdAt: nil, updatedAt: nil
      )
    ]

    await sut.fetchDashboardData()

    XCTAssertTrue(sut.hasHighlightVideo)
    // Delta from a real video link (+0.15) must be reflected, not hardcoded to false.
    XCTAssertTrue(sut.missingProfileFields.allSatisfy { $0.id != "video" })
  }

  func testFetchDashboardDataExcludesHighlightVideoFromCompletenessWhenNoLinks() async {
    authenticateUser()
    await loadFamilyContext()
    mockPreferenceService.stubbedPlayerDetails = PlayerDetails(graduationYear: 2028)
    mockVideoLinksService.links = []

    await sut.fetchDashboardData()

    XCTAssertFalse(sut.hasHighlightVideo)
    XCTAssertTrue(sut.missingProfileFields.contains { $0.id == "video" })
  }

  func testFetchDashboardDataCompletenessDeltaFromHighlightVideo() async {
    authenticateUser()
    await loadFamilyContext()
    mockPreferenceService.stubbedPlayerDetails = PlayerDetails(graduationYear: 2028)

    mockVideoLinksService.links = []
    await sut.fetchDashboardData()
    let withoutVideo = sut.profileCompleteness

    mockVideoLinksService.links = [
      VideoLink(
        id: "link-1", userId: "test-user-id", familyUnitId: nil,
        platform: .hudl, url: "https://hudl.com/video", title: nil, position: 0,
        healthStatus: .unknown, lastHealthCheck: nil, createdAt: nil, updatedAt: nil
      )
    ]
    await sut.fetchDashboardData()
    let withVideo = sut.profileCompleteness

    XCTAssertEqual(withVideo - withoutVideo, 0.15, accuracy: 0.0001)
  }

  // MARK: - Cancellation (a widget tap / tab switch cancels the view's .task mid-fetch)

  func testFetchDashboardData_urlCancelled_showsNoError() async {
    authenticateUser()
    await loadFamilyContext()
    mockDashboardService.fetchStatsError = URLError(.cancelled)

    await sut.fetchDashboardData()

    XCTAssertNil(sut.errorMessage)
    XCTAssertFalse(sut.isLoading)
  }

  // MARK: - Quick tasks: newest first, so a new task is visible without scrolling the widget

  func testAddTask_insertsNewestFirst() {
    authenticateUser()
    sut.addTask("First")
    sut.addTask("Second")

    XCTAssertEqual(sut.quickTasks.map(\.text), ["Second", "First"])
    XCTAssertEqual(mockTaskStorage.storedTasks.values.first?.map(\.text), ["Second", "First"])
  }
}

private extension DashboardViewModelTests {
  /// `fetchDashboardData` no longer reads the family itself (the family gate already did), so tests load it first.
  func loadFamilyContext() async {
    setupFamilyContext()
    await familyManager.loadFamilyData()
  }
}
