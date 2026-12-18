import XCTest
@testable import TheRecruitingCompass

private final class LoadClock: @unchecked Sendable {
  var now = Date(timeIntervalSince1970: 1_800_000_000)
}

/// Dashboard perf audit, Phase 1: a cold launch must not repeat the family load, stats must not gate the
/// widgets, and passive triggers must not reload data that is seconds old.
@MainActor
final class DashboardLoadPerformanceTests: XCTestCase {
  nonisolated deinit {}
  private var auth: MockAuthManager!
  private var dashboard: MockDashboardService!
  private var familyService: MockFamilyService!
  private var familyManager: FamilyManager!
  private var videoLinks: MockVideoLinksService!
  private var clock: LoadClock!
  private var sut: DashboardViewModel!

  override func setUp() async throws {
    try await super.setUp()
    auth = MockAuthManager()
    dashboard = MockDashboardService()
    familyService = MockFamilyService()
    videoLinks = MockVideoLinksService()
    clock = LoadClock()
    familyManager = FamilyManager(
      familyService: familyService, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService()
    )
    let clock = clock!
    sut = DashboardViewModel(
      authManager: auth,
      dashboardService: dashboard,
      taskStorage: MockQuickTaskStorage(),
      familyManager: familyManager,
      preferenceService: MockPreferenceService(),
      videoLinksService: videoLinks,
      now: { clock.now }
    )
    await signIn()
  }

  override func tearDown() async throws {
    sut = nil
    familyManager = nil
    try await super.tearDown()
  }

  // MARK: - I1 family load

  func testFetchDashboardDataDoesNotReloadTheFamily() async {
    let loadsBefore = familyService.getMembershipsCallCount

    await sut.fetchDashboardData()

    XCTAssertEqual(familyService.getMembershipsCallCount, loadsBefore)
    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
  }

  func testPullToRefreshReloadsTheFamilyThenTheDashboard() async {
    let loadsBefore = familyService.getMembershipsCallCount

    await sut.refresh()

    XCTAssertEqual(familyService.getMembershipsCallCount, loadsBefore + 1)
    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
  }

  // MARK: - I2 upcoming events

  func testEventsAreRequestedFromTheLocalToday() async {
    await sut.fetchEvents()

    XCTAssertEqual(dashboard.lastFetchEventsStartingOnOrAfter, LocalDateString.today(now: clock.now))
    XCTAssertEqual(dashboard.lastFetchEventsLimit, 10)
  }

  func testLocalTodayIsTheDeviceDayNotTheUTCDay() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Chicago"))
    // 2026-12-18 02:30 UTC is still the evening of the 17th in Chicago.
    let lateEvening = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-18T02:30:00Z"))

    XCTAssertEqual(LocalDateString.today(now: lateEvening, calendar: calendar), "2026-12-17")
  }

  func testLocalTodayStaysGregorianOnABuddhistCalendar() throws {
    var calendar = Calendar(identifier: .buddhist)
    calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
    let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-17T12:00:00Z"))

    XCTAssertEqual(LocalDateString.today(now: date, calendar: calendar), "2026-12-17")
  }

  // MARK: - I3 stats failure

  func testStatsFailureStillLoadsWidgets() async {
    dashboard.shouldThrowFetchStats = true

    await sut.fetchDashboardData()

    XCTAssertTrue(sut.statsLoadFailed)
    XCTAssertTrue(sut.showsWidgets)
    XCTAssertEqual(dashboard.fetchEventsCallCount, 1)
    XCTAssertEqual(dashboard.fetchMetricsCallCount, 1)
    XCTAssertNotNil(sut.errorMessage)
  }

  func testWidgetsStartWhileStatsAreStillLoading() async throws {
    let gate = AsyncGate()
    dashboard.fetchStatsGate = gate
    let load = Task { await sut.fetchDashboardData() }
    let statsRequested = await gate.untilEntered()
    XCTAssertTrue(statsRequested)

    var widgetsStarted = false
    for _ in 0..<200 where !widgetsStarted {
      widgetsStarted = dashboard.fetchEventsCallCount == 1
      await Task.yield()
    }
    gate.open()
    await load.value

    XCTAssertTrue(widgetsStarted, "events must be requested while stats are still in flight")
  }

  func testEmptyStatsHideWidgetsWithoutAFailure() async {
    dashboard.stubbedStats = DashboardStats(
      coachCount: 0, schoolCount: 0, interactionCount: 0, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil
    )

    await sut.fetchDashboardData()

    XCTAssertFalse(sut.statsLoadFailed)
    XCTAssertFalse(sut.showsWidgets)
  }

  // MARK: - I4 reload churn

  func testLoadIfStaleSkipsInsideTheFreshnessWindow() async {
    await sut.loadIfStale()
    clock.now = clock.now.addingTimeInterval(DashboardViewModel.freshnessWindow - 1)
    await sut.loadIfStale()

    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
  }

  func testLoadIfStaleReloadsOnceTheWindowPasses() async {
    await sut.loadIfStale()
    clock.now = clock.now.addingTimeInterval(DashboardViewModel.freshnessWindow + 1)
    await sut.loadIfStale()

    XCTAssertEqual(dashboard.fetchStatsCallCount, 2)
  }

  func testExplicitFetchAlwaysReloadsEvenWhenFresh() async {
    await sut.loadIfStale()
    await sut.fetchDashboardData()

    XCTAssertEqual(dashboard.fetchStatsCallCount, 2)
  }

  func testAFailedLoadIsNotFresh() async {
    dashboard.shouldThrowFetchStats = true
    await sut.loadIfStale()
    dashboard.shouldThrowFetchStats = false
    await sut.loadIfStale()

    XCTAssertEqual(dashboard.fetchStatsCallCount, 2)
  }

  func testLoadIfStaleJoinsALoadInFlight() async {
    let gate = AsyncGate()
    dashboard.fetchStatsGate = gate
    let first = Task { await sut.loadIfStale() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    let second = Task { await sut.loadIfStale() }
    await Task.yield()
    gate.open()
    await first.value
    await second.value

    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
  }

  func testRealtimeEventsAnsweredByOneLoad() async {
    await sut.loadIfStale()
    clock.now = clock.now.addingTimeInterval(5)
    sut.noteRealtimeEvent()
    sut.noteRealtimeEvent()
    sut.noteRealtimeEvent()

    await sut.refreshAfterRealtimeEvents()
    await sut.refreshAfterRealtimeEvents()

    XCTAssertEqual(dashboard.fetchStatsCallCount, 2)
  }

  func testRealtimeEventAlreadyCoveredByALaterLoadIsNotRepeated() async {
    sut.noteRealtimeEvent()
    clock.now = clock.now.addingTimeInterval(1)
    await sut.fetchDashboardData()

    await sut.refreshAfterRealtimeEvents()

    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
  }

  func testDebouncerCoalescesABurstIntoOneAction() async throws {
    let debouncer = RefreshDebouncer(delay: .milliseconds(40))
    var runs = 0
    for _ in 0..<5 { debouncer.schedule { runs += 1 } }

    try await Task.sleep(for: .milliseconds(300))

    XCTAssertEqual(runs, 1)
  }

  // MARK: - I6 profile completeness

  func testHighlightVideoCheckDoesNotDownloadTheLinks() async {
    await sut.fetchPlayerProfile()

    XCTAssertEqual(videoLinks.hasVideoLinkCallCount, 1)
  }

  func testHighlightVideoIsReadFromTheExistenceCheck() async {
    videoLinks.links = [
      VideoLink(
        id: "v1", userId: "user-1", familyUnitId: nil, platform: .youtube, url: "https://youtu.be/x", title: nil,
        position: 0, healthStatus: .unknown, lastHealthCheck: nil, createdAt: nil, updatedAt: nil
      )
    ]

    await sut.fetchPlayerProfile()

    XCTAssertTrue(sut.hasHighlightVideo)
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

@MainActor
final class DashboardSecondaryLoadTests: XCTestCase {
  nonisolated deinit {}

  func testVerifiedUserBannerDoesNotRefreshTheSession() async {
    let auth = MockAuthManager()
    auth.user = verifiedUser(confirmed: true)

    await EmailVerificationBannerViewModel(authManager: auth).refresh()

    XCTAssertEqual(auth.refreshSessionCallCount, 0)
  }

  func testUnverifiedUserBannerStillRefreshesTheSession() async {
    let auth = MockAuthManager()
    auth.user = verifiedUser(confirmed: false)

    await EmailVerificationBannerViewModel(authManager: auth).refresh()

    XCTAssertEqual(auth.refreshSessionCallCount, 1)
  }

  func testDashboardCardLoadsTheProfileWithoutSchools() async {
    let schools = MockSchoolsService()
    let viewModel = PublicProfileViewModel(
      service: MockPublicProfileManaging(), authManager: MockAuthManager(), familyUnitId: "family-1",
      schoolsService: schools
    )

    await viewModel.load(includeSchools: false)

    XCTAssertEqual(schools.fetchSchoolsCallCount, 0)
  }

  func testEditorStillLoadsSchools() async {
    let schools = MockSchoolsService()
    let viewModel = PublicProfileViewModel(
      service: MockPublicProfileManaging(), authManager: MockAuthManager(), familyUnitId: "family-1",
      schoolsService: schools
    )

    await viewModel.load()

    XCTAssertEqual(schools.fetchSchoolsCallCount, 1)
  }

  private func verifiedUser(confirmed: Bool) -> User {
    User(
      id: "u1", email: "u@example.com", emailConfirmedAt: confirmed ? "2026-01-01T00:00:00Z" : nil, fullName: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil
    )
  }
}
