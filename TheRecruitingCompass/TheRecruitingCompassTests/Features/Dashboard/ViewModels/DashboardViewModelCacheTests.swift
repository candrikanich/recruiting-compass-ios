import Helpers
import Supabase
import XCTest
@testable import TheRecruitingCompass

/// ios#868: the last dashboard paints first, the usual load replaces it.
@MainActor
final class DashboardViewModelCacheTests: XCTestCase {
  nonisolated deinit {}
  private var directory: URL!
  private var cache: DashboardCache!
  private var auth: MockAuthManager!
  private var dashboard: MockDashboardService!
  private var summary: MockDashboardSummaryService!
  private var familyService: MockFamilyService!
  private var preferences: MockPreferenceService!
  private var familyManager: FamilyManager!
  private var announcer: MockAccessibilityAnnouncer!
  private var sut: DashboardViewModel!
  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let mine = DashboardCacheScope(userId: "user-1", familyUnitId: "family-1", athleteId: "user-1", role: "player")

  override func setUp() async throws {
    try await super.setUp()
    directory = URL.temporaryDirectory.appending(path: "DashboardVMCache-\(UUID().uuidString)", directoryHint: .isDirectory)
    cache = DashboardCache(directory: directory)
    auth = MockAuthManager()
    dashboard = MockDashboardService()
    summary = MockDashboardSummaryService()
    familyService = MockFamilyService()
    preferences = MockPreferenceService()
    announcer = MockAccessibilityAnnouncer()
    familyManager = FamilyManager(
      familyService: familyService, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService(),
      dashboardCache: cache
    )
    sut = makeViewModel()
    signIn(userId: "user-1")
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

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: directory)
    sut = nil
    familyManager = nil
    try await super.tearDown()
  }

  private func makeViewModel() -> DashboardViewModel {
    let viewModel = DashboardViewModel(
      authManager: auth,
      dashboardService: dashboard,
      taskStorage: MockQuickTaskStorage(),
      familyManager: familyManager,
      preferenceService: preferences,
      videoLinksService: MockVideoLinksService(),
      summaryService: summary,
      summaryErrorReporter: { _ in },
      dashboardCache: cache,
      announcer: announcer,
      now: { [now] in now }
    )
    viewModel.isSummaryRPCEnabled = { true }
    viewModel.isCacheEnabled = { true }
    return viewModel
  }

  private func signIn(userId: String) {
    auth.setMockUser(
      User(
        id: userId, email: "u@example.com", emailConfirmedAt: "2024-01-01T00:00:00Z", fullName: nil,
        createdAt: "2024-01-01T00:00:00Z", updatedAt: "2024-01-01T00:00:00Z", role: nil, dateOfBirth: nil
      )
    )
  }

  /// The fixture with nine schools, so the saved copy is told apart from the server's two.
  private func saved(contract: Int = 1, family: String = "family-1") -> DashboardSummary {
    DashboardSummaryFixtures.decode(
      DashboardSummaryFixtures.fullJSON
        .replacingOccurrences(of: "\"schools\": 2,", with: "\"schools\": 9,")
        .replacingOccurrences(of: "\"contract\": 1,", with: "\"contract\": \(contract),")
        .replacingOccurrences(of: "\"family-1\"", with: "\"\(family)\""))
  }

  private func seed(_ scope: DashboardCacheScope? = nil, summary value: DashboardSummary? = nil) {
    cache.save(value ?? saved(), .summary, scope: scope ?? mine, savedAt: now.addingTimeInterval(-7200))
  }

  private func storedSchoolCount(_ scope: DashboardCacheScope? = nil) -> Int? {
    cache.load(DashboardSummary.self, .summary, scope: scope ?? mine)?.value.counts?.schools
  }

  /// What is on screen while the refresh is still in flight.
  private func screenDuringLoad(of viewModel: DashboardViewModel? = nil) async -> (schools: Int?, note: DashboardCacheNote?) {
    let viewModel = viewModel ?? sut!
    var seen: (Int?, DashboardCacheNote?) = (nil, nil)
    summary.gate = { seen = (viewModel.stats?.schoolCount, viewModel.cacheNote) }
    await viewModel.fetchDashboardData()
    summary.gate = nil
    return seen
  }

  // MARK: - Stale, then fresh

  func testTheSavedDashboardShowsWhileTheRefreshRunsThenTheFreshOneReplacesIt() async {
    seed()

    let during = await screenDuringLoad()

    XCTAssertEqual(during.schools, 9)
    XCTAssertEqual(during.note, DashboardCacheNote(savedAt: now.addingTimeInterval(-7200)))
    XCTAssertEqual(sut.stats?.schoolCount, 2)
    XCTAssertNil(sut.cacheNote)
    XCTAssertEqual(announcer.announcedMessages, ["Updated 2 hours ago"])
  }

  func testAFreshLoadIsSavedForTheNextLaunch() async {
    await sut.fetchDashboardData()

    XCTAssertEqual(storedSchoolCount(), 2)
    let relaunched = makeViewModel()
    let during = await screenDuringLoad(of: relaunched)
    XCTAssertEqual(during.schools, 2)
    XCTAssertEqual(during.note?.savedAt, now)
  }

  func testAPullToRefreshAfterAFreshLoadNeverGoesBackToTheSavedCopy() async {
    await sut.fetchDashboardData()

    let during = await screenDuringLoad()

    XCTAssertNil(during.note)
    XCTAssertTrue(announcer.announcedMessages.isEmpty)
  }

  // MARK: - Home Screen widget

  private func widgetUpdate() -> NextUpWidgetUpdate {
    var input = NextUpContent.Input()
    input.progress.checklist.dismissedAt = now
    let timeline = TimelineViewModel(
      tasksService: MockTasksService(), apiService: MockTimelineAPIService(), preferenceService: MockPreferenceManager(),
      authManager: auth, familyManager: familyManager, dashboardService: dashboard, dashboardCache: cache)
    return sut.widgetPublication(
      content: NextUpContent(input), timeline: timeline, isShown: true, isParent: false, athleteFullName: nil).update
  }

  func testTheWidgetWaitsForTheFreshDashboard() async {
    seed()
    var during: NextUpWidgetUpdate?
    summary.gate = { [unowned self] in during = widgetUpdate() }

    await sut.fetchDashboardData()

    XCTAssertEqual(during, .keep)
    XCTAssertEqual(widgetUpdate(), .show(step: nil, then: nil, viewer: .player))
  }

  func testARefusedDashboardClearsTheWidgetUntilAccessIsBack() async {
    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .show(step: nil, then: nil, viewer: .player))
    summary.result = .failure(denied)
    dashboard.fetchStatsError = denied

    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .clear)

    summary.result = .success(DashboardSummaryFixtures.full)
    dashboard.fetchStatsError = nil
    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .show(step: nil, then: nil, viewer: .player))
  }

  func testARefusedStatsReadClearsTheWidgetWhenTheSummaryWasOnlyUnreachable() async {
    summary.result = .failure(URLError(.timedOut))
    dashboard.fetchStatsError = denied

    await sut.fetchDashboardData()

    XCTAssertEqual(widgetUpdate(), .clear)
  }

  /// Row security answers a removed member's per-table reads with no rows, not with an error.
  func testTablesThatStillAnswerDoNotUndoARefusedSummary() async {
    summary.result = .failure(denied)

    await sut.fetchDashboardData()

    XCTAssertNotNil(sut.stats)
    XCTAssertEqual(widgetUpdate(), .clear)
  }

  /// The athlete's own events and offers stay readable to them, so only the family's schools count.
  func testTablesWithoutTheFamilysSchoolsDoNotEndARefusal() async {
    summary.result = .failure(denied)
    await sut.fetchDashboardData()
    summary.result = .failure(URLError(.timedOut))
    dashboard.stubbedStats = tableStats(schools: 0)

    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .clear)

    sut.isSummaryRPCEnabled = { false }
    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .clear)
  }

  func testTablesWithTheFamilysSchoolsEndAnEarlierRefusal() async {
    summary.result = .failure(denied)
    dashboard.stubbedStats = tableStats(schools: 1)
    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .clear, "the load that was refused can't end its own refusal")
    summary.result = .failure(URLError(.timedOut))

    await sut.fetchDashboardData()

    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  func testASummaryWithNoSchoolsStillEndsARefusal() async {
    summary.result = .failure(denied)
    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .clear)
    summary.result = .success(DashboardSummaryFixtures.decode(
      DashboardSummaryFixtures.fullJSON.replacingOccurrences(of: "\"schools\": 2,", with: "\"schools\": 0,")))

    await sut.fetchDashboardData()

    XCTAssertEqual(sut.stats?.schoolCount, 0)
    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  private func tableStats(schools: Int) -> DashboardStats {
    DashboardStats(
      coachCount: 0, schoolCount: schools, interactionCount: 0, upcomingEventCount: 2, totalOffers: 1,
      acceptedOffers: 0, acceptanceRate: 0)
  }

  func testARefusalForOneAthleteLeavesTheNextAthletesWidgetAlone() async {
    summary.result = .failure(denied)
    dashboard.fetchStatsError = denied
    await sut.fetchDashboardData()
    XCTAssertEqual(widgetUpdate(), .clear)
    familyManager.familyMembers.append(
      FamilyMember(
        id: "member-2", userId: "athlete-2", familyUnitId: "family-1", role: "player", addedAt: nil, user: nil))

    familyManager.selectAthlete("member-2")

    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  func testARefusalFromAReplacedLoadLeavesTheWidgetAlone() async {
    await sut.fetchDashboardData()

    sut.dropDashboardIfAccessDenied(denied, requestedFor: mine, generation: 0)

    XCTAssertNotEqual(widgetUpdate(), .clear)
  }

  func testAFailedRefreshLeavesTheWidgetAlone() async {
    seed()
    summary.result = .failure(URLError(.notConnectedToInternet))
    dashboard.shouldThrowFetchStats = true

    await sut.fetchDashboardData()

    XCTAssertEqual(widgetUpdate(), .keep)
  }

  // MARK: - Isolation

  func testAnotherAccountsDashboardIsNeverShownAndIsRemoved() async {
    let theirs = DashboardCacheScope(userId: "user-2", familyUnitId: "family-1", athleteId: "user-2", role: "player")
    seed(theirs)

    let during = await screenDuringLoad()

    XCTAssertNil(during.schools)
    XCTAssertNil(during.note)
    XCTAssertNil(storedSchoolCount(theirs))
  }

  func testAnotherAthletesOrRolesDashboardIsNeverShown() async {
    seed(DashboardCacheScope(userId: "user-1", familyUnitId: "family-1", athleteId: "other", role: "player"))
    let otherAthlete = await screenDuringLoad()

    cache.purgeAll()
    seed(DashboardCacheScope(userId: "user-1", familyUnitId: "family-1", athleteId: "user-1", role: "parent"))
    let otherRole = await screenDuringLoad(of: makeViewModel())

    XCTAssertNil(otherAthlete.schools)
    XCTAssertNil(otherRole.schools)
  }

  func testSwitchingAthleteDropsTheNoteAndShowsThatAthletesOwnCopy() async {
    seed()
    summary.result = .failure(URLError(.notConnectedToInternet))
    dashboard.shouldThrowFetchStats = true
    await sut.fetchDashboardData()
    XCTAssertNotNil(sut.cacheNote)

    familyManager.familyMembers.append(
      FamilyMember(
        id: "member-2", userId: "athlete-2", familyUnitId: "family-1", role: "player", addedAt: nil, user: nil))
    familyManager.selectAthlete("member-2")
    await sut.fetchDashboardData()

    XCTAssertNil(sut.cacheNote)
  }

  func testAResponseThatLandsAfterTheAccountChangedIsNotSaved() async {
    summary.gate = { [unowned self] in signIn(userId: "user-2") }

    await sut.fetchDashboardData()

    XCTAssertNil(storedSchoolCount())
  }

  func testAResponseThatLandsAfterTheAthleteChangedIsNotSaved() async {
    familyManager.familyMembers.append(
      FamilyMember(
        id: "member-2", userId: "athlete-2", familyUnitId: "family-1", role: "player", addedAt: nil, user: nil))
    summary.gate = { [unowned self] in familyManager.selectAthlete("member-2") }

    await sut.fetchDashboardData()

    XCTAssertNil(storedSchoolCount())
  }

  // MARK: - Contract

  func testASavedCopyFromAnotherContractIsNotShown() async {
    seed(summary: saved(contract: 2))

    let during = await screenDuringLoad()

    XCTAssertNil(during.schools)
  }

  func testASavedCopyForAnotherFamilyIsNotShown() async {
    seed(summary: saved(family: "family-2"))

    let during = await screenDuringLoad()

    XCTAssertNil(during.schools)
  }

  func testAResponseFromAnUnknownContractIsNotSaved() async {
    summary.result = .success(saved(contract: 2))

    await sut.fetchDashboardData()

    XCTAssertNil(storedSchoolCount())
  }

  func testAResponseForAnotherFamilyIsNotSaved() async {
    summary.result = .success(saved(family: "family-2"))

    await sut.fetchDashboardData()

    XCTAssertNil(storedSchoolCount())
  }

  func testAMembershipThatBelongsToAnotherAccountGivesNoCacheScope() {
    XCTAssertEqual(familyManager.dashboardCacheScope(userId: "user-1"), mine)
    XCTAssertNil(familyManager.dashboardCacheScope(userId: "user-2"))
  }

  // MARK: - Kill switch

  func testTheKillSwitchStopsBothReadingAndWriting() async {
    seed()
    let defaults = UserDefaults(suiteName: "DashboardVMCache-\(UUID().uuidString)")!
    defaults.set([FeatureKey.dashboardCache.rawValue], forKey: FeatureFlagStore.persistedKey)
    sut.useFeatureFlags(FeatureFlagStore(service: MockFeatureFlagService(), defaults: defaults))

    let during = await screenDuringLoad()

    XCTAssertNil(during.schools)
    XCTAssertNil(during.note)
    XCTAssertEqual(storedSchoolCount(), 9, "nothing was written over the seeded copy")
  }

  func testWithTheSwitchOnTheSameWiringReadsTheCache() async {
    seed()
    let defaults = UserDefaults(suiteName: "DashboardVMCache-\(UUID().uuidString)")!
    sut.useFeatureFlags(FeatureFlagStore(service: MockFeatureFlagService(), defaults: defaults))

    let during = await screenDuringLoad()

    XCTAssertEqual(during.schools, 9)
  }

  func testWithTheSummaryReadSwitchedOffTheSavedSummaryIsNotShown() async {
    seed()
    sut.isSummaryRPCEnabled = { false }

    await sut.fetchDashboardData()

    XCTAssertTrue(announcer.announcedMessages.isEmpty)
    XCTAssertNil(sut.cacheNote)
  }

  // MARK: - Failed refresh

  func testAFailedRefreshKeepsTheSavedDashboardAndSaysSo() async {
    seed()
    summary.result = .failure(URLError(.notConnectedToInternet))
    dashboard.shouldThrowFetchStats = true
    dashboard.shouldThrowFetchSchools = true

    await sut.fetchDashboardData()

    XCTAssertEqual(sut.stats?.schoolCount, 9)
    XCTAssertEqual(sut.coachFollowupTotal, 6)
    XCTAssertEqual(sut.coachTotal, 7)
    XCTAssertEqual(sut.allSchools.count, 2)
    XCTAssertEqual(sut.cacheNote?.refreshFailed, true)
    XCTAssertNil(sut.errorMessage)
    XCTAssertFalse(sut.statsLoadFailed)
    XCTAssertEqual(announcer.announcedMessages, ["Updated 2 hours ago", "Couldn't refresh. Showing your last view."])
    XCTAssertEqual(storedSchoolCount(), 9)
  }

  func testAServerErrorKeepsTheSavedDashboard() async {
    seed()
    summary.result = .failure(httpError(500))
    dashboard.fetchStatsError = httpError(503)

    await sut.fetchDashboardData()

    XCTAssertEqual(sut.stats?.schoolCount, 9)
    XCTAssertEqual(sut.cacheNote?.refreshFailed, true)
    XCTAssertEqual(storedSchoolCount(), 9)
  }

  // MARK: - Access revoked

  private var denied: PostgrestError { PostgrestError(code: "42501", message: "not a member of this family") }

  private func httpError(_ status: Int) -> HTTPError {
    HTTPError(
      data: Data(),
      response: HTTPURLResponse(
        url: URL(string: "https://example.test")!, statusCode: status, httpVersion: nil, headerFields: nil)!)
  }

  private var seededOverview: String? { cache.load(String.self, .overview, scope: mine)?.value }

  private func failPerTableReads() {
    dashboard.shouldThrowFetchSchools = true
    dashboard.shouldThrowFetchEvents = true
    dashboard.shouldThrowFetchMetrics = true
    dashboard.shouldThrowFetchInteractions = true
  }

  private func assertNothingSavedIsLeft(file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertNil(sut.cacheNote, file: file, line: line)
    XCTAssertNotEqual(sut.stats?.schoolCount, 9, file: file, line: line)
    XCTAssertNil(sut.coachFollowupTotal, file: file, line: line)
    XCTAssertNil(sut.coachTotal, file: file, line: line)
    XCTAssertTrue(sut.allSchools.isEmpty, file: file, line: line)
    XCTAssertTrue(sut.coachesNeedingFollowup.isEmpty, file: file, line: line)
    XCTAssertTrue(sut.events.isEmpty, file: file, line: line)
    XCTAssertTrue(sut.metrics.isEmpty, file: file, line: line)
    XCTAssertTrue(sut.interactionTrends.isEmpty, file: file, line: line)
    XCTAssertNil(sut.interactionTrendsLastDate, file: file, line: line)
    XCTAssertNil(storedSchoolCount(), file: file, line: line)
    XCTAssertNil(seededOverview, file: file, line: line)
  }

  func testAPermissionDeniedRefreshDropsTheSavedDashboardAndShowsTheError() async {
    seed()
    cache.save("steps", .overview, scope: mine, savedAt: now)
    summary.result = .failure(denied)
    dashboard.fetchStatsError = denied
    failPerTableReads()

    await sut.fetchDashboardData()

    assertNothingSavedIsLeft()
    XCTAssertEqual(sut.errorMessage, "Couldn't load Home. Pull to refresh.")
    XCTAssertTrue(sut.statsLoadFailed)
  }

  func testADeniedSummaryDropsTheSavedCopyEvenWhenTheNextReadIsOffline() async {
    seed()
    cache.save("steps", .overview, scope: mine, savedAt: now)
    summary.result = .failure(denied)
    dashboard.fetchStatsError = URLError(.notConnectedToInternet)
    failPerTableReads()

    await sut.fetchDashboardData()

    assertNothingSavedIsLeft()
    XCTAssertEqual(sut.errorMessage, "Couldn't load Home. Pull to refresh.")
  }

  func testADeniedPerTableReadDropsTheSavedCopyWhenTheSummaryWasOnlyUnreachable() async {
    seed()
    cache.save("steps", .overview, scope: mine, savedAt: now)
    summary.result = .failure(URLError(.timedOut))
    dashboard.fetchStatsError = httpError(403)
    failPerTableReads()

    await sut.fetchDashboardData()

    assertNothingSavedIsLeft()
    XCTAssertEqual(sut.errorMessage, "Couldn't load Home. Pull to refresh.")
  }

  func testADeniedRefreshAfterAFreshLoadClearsWhatIsOnScreen() async {
    await sut.fetchDashboardData()
    XCTAssertEqual(sut.stats?.schoolCount, 2)
    summary.result = .failure(denied)
    dashboard.fetchStatsError = denied
    failPerTableReads()

    await sut.fetchDashboardData()

    XCTAssertNotEqual(sut.stats?.schoolCount, 2)
    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertNil(storedSchoolCount())
  }

  func testADeniedSummaryWithTheCacheSwitchOffStillRemovesTheFile() async {
    seed()
    sut.isCacheEnabled = { false }
    summary.result = .failure(denied)

    await sut.fetchDashboardData()

    XCTAssertNil(storedSchoolCount())
  }

  func testADenialThatLandsAfterAnAthleteSwitchDropsTheRequestedAthletesCopy() async {
    let theirs = DashboardCacheScope(userId: "user-1", familyUnitId: "family-1", athleteId: "athlete-2", role: "player")
    seed()
    seed(theirs)
    familyManager.familyMembers.append(
      FamilyMember(
        id: "member-2", userId: "athlete-2", familyUnitId: "family-1", role: "player", addedAt: nil, user: nil))
    summary.result = .failure(denied)
    summary.gate = { [unowned self] in familyManager.selectAthlete("member-2") }

    await sut.fetchDashboardData()

    XCTAssertNil(storedSchoolCount())
    XCTAssertEqual(storedSchoolCount(theirs), 9)
  }

  func testAStatsRefusalThatLandsAfterAnAthleteSwitchDropsTheRequestedAthletesCopy() async {
    let theirs = DashboardCacheScope(userId: "user-1", familyUnitId: "family-1", athleteId: "athlete-2", role: "player")
    seed()
    seed(theirs)
    familyManager.familyMembers.append(
      FamilyMember(
        id: "member-2", userId: "athlete-2", familyUnitId: "family-1", role: "player", addedAt: nil, user: nil))
    summary.result = .failure(URLError(.timedOut))
    dashboard.fetchStatsError = denied
    let gate = AsyncGate(timeout: .seconds(30))
    dashboard.fetchStatsGate = gate
    let load = Task { await sut.fetchDashboardData() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    familyManager.selectAthlete("member-2")
    gate.open()
    await load.value

    XCTAssertNil(storedSchoolCount())
    XCTAssertEqual(storedSchoolCount(theirs), 9)
  }

  func testAStatsRefusalFromAReplacedLoadLeavesTheNewerLoadOnScreen() async {
    sut.isSummaryRPCEnabled = { false }
    let gate = AsyncGate(blockedEntries: 1, timeout: .seconds(30))
    dashboard.fetchStatsGate = gate
    let replaced = Task { await sut.fetchDashboardData() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await sut.fetchDashboardData()

    dashboard.fetchStatsError = denied
    gate.open()
    await replaced.value

    XCTAssertEqual(sut.stats?.schoolCount, 10)
    XCTAssertNil(sut.errorMessage)
  }

  // Two athletes, so the newer load has its own cache entry: a refusal always removes the refused scope's file.
  func testASummaryRefusalFromAReplacedLoadLeavesTheNewerLoadOnScreen() async {
    let theirs = DashboardCacheScope(userId: "user-1", familyUnitId: "family-1", athleteId: "athlete-2", role: "player")
    familyManager.familyMembers.append(FamilyMember(
      id: "member-2", userId: "athlete-2", familyUnitId: "family-1", role: "player", addedAt: nil, user: nil))
    let gate = AsyncGate(blockedEntries: 1, timeout: .seconds(30))
    summary.gate = { await gate.wait() }
    let replaced = Task { await sut.fetchDashboardData() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    familyManager.selectAthlete("member-2")
    await sut.fetchDashboardData()

    summary.result = .failure(denied)
    // The replaced load is cancelled, so its per-table stats read ends that way too and cannot touch the screen.
    dashboard.fetchStatsError = CancellationError()
    gate.open()
    await replaced.value

    XCTAssertEqual(sut.stats?.schoolCount, 2)
    XCTAssertEqual(sut.allSchools.count, 2)
    XCTAssertEqual(sut.coachTotal, 7)
    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(storedSchoolCount(theirs), 2)
    XCTAssertNil(storedSchoolCount())
  }

  func testADeniedSummaryClearsAFreshDashboardWhenTheStatsReadIsOffline() async {
    await sut.fetchDashboardData()
    XCTAssertFalse(sut.allSchools.isEmpty)
    summary.result = .failure(denied)
    dashboard.fetchStatsError = URLError(.notConnectedToInternet)
    failPerTableReads()

    await sut.fetchDashboardData()

    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertEqual(sut.stats?.schoolCount, 0, "the DEBUG placeholder for a failed load, not the old count")
  }

  func testADeniedStatsReadClearsAFreshDashboardWhenTheSummaryIsOffline() async {
    await sut.fetchDashboardData()
    XCTAssertFalse(sut.allSchools.isEmpty)
    summary.result = .failure(URLError(.timedOut))
    dashboard.fetchStatsError = denied
    failPerTableReads()

    await sut.fetchDashboardData()

    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertEqual(sut.stats?.schoolCount, 0, "the DEBUG placeholder for a failed load, not the old count")
  }

  // A generation older than the newest load's: the refusal answers a request that was since replaced.
  func testARefusalFromAReplacedLoadLeavesNewerDataAloneButRemovesTheFile() async {
    await sut.fetchDashboardData()

    sut.dropDashboardIfAccessDenied(denied, requestedFor: mine, generation: 0)

    XCTAssertEqual(sut.stats?.schoolCount, 2)
    XCTAssertFalse(sut.allSchools.isEmpty)
    XCTAssertNil(storedSchoolCount())
  }

  func testARefusalFromAReplacedLoadStillClearsItsOwnSavedCopyFromTheScreen() {
    sut.showCached(saved().body(familyUnitId: "family-1"), savedAt: now, scope: mine)
    XCTAssertEqual(sut.stats?.schoolCount, 9)
    XCTAssertFalse(sut.allSchools.isEmpty)
    XCTAssertEqual(sut.widgetLoads[.upcomingEvents], .loaded)

    sut.dropDashboardIfAccessDenied(denied, requestedFor: mine, generation: -1)

    XCTAssertEqual(widgetUpdate(), .clear)
    XCTAssertNil(sut.cacheNote)
    XCTAssertNil(sut.stats)
    XCTAssertNil(sut.lastUpdated)
    XCTAssertTrue(sut.allSchools.isEmpty)
    for id in [DashboardWidgetID.upcomingEvents, .performance, .interactionTrends, .coachFollowup] {
      XCTAssertEqual(sut.widgetLoads[id], .failed, "\(id)")
    }
  }

  func testARefusalForAnotherScopeFromAReplacedLoadLeavesTheSavedCopyOnScreen() async {
    let theirs = DashboardCacheScope(userId: "user-1", familyUnitId: "family-1", athleteId: "athlete-2", role: "player")
    seed()
    summary.result = .failure(URLError(.notConnectedToInternet))
    dashboard.shouldThrowFetchStats = true
    await sut.fetchDashboardData()

    sut.dropDashboardIfAccessDenied(denied, requestedFor: theirs, generation: 0)

    XCTAssertNotNil(sut.cacheNote)
    XCTAssertEqual(sut.stats?.schoolCount, 9)
    XCTAssertEqual(storedSchoolCount(), 9)
  }

  func testAMembershipReadWithTheSwitchesOffStillRemovesALostFamily() async {
    let lost = DashboardCacheScope(userId: "user-1", familyUnitId: "family-lost", athleteId: "user-1", role: "player")
    seed(lost)
    sut.isCacheEnabled = { false }
    sut.isSummaryRPCEnabled = { false }

    await familyManager.loadFamilyData(forceFresh: true)

    XCTAssertNil(storedSchoolCount(lost))
  }

  func testARetryThatFailsAgainAnnouncesNothingMoreAndASuccessClearsTheNote() async {
    seed()
    summary.result = .failure(URLError(.notConnectedToInternet))
    dashboard.shouldThrowFetchStats = true
    await sut.fetchDashboardData()

    await sut.fetchDashboardData()
    XCTAssertEqual(announcer.announcedMessages.count, 2)
    XCTAssertEqual(sut.cacheNote?.refreshFailed, true)

    summary.result = .success(DashboardSummaryFixtures.full)
    await sut.fetchDashboardData()
    XCTAssertNil(sut.cacheNote)
    XCTAssertEqual(sut.stats?.schoolCount, 2)
  }

  func testWhenOnlyTheSummaryFailsThePerTableReadsReplaceTheSavedCopy() async {
    seed()
    summary.result = .failure(URLError(.badServerResponse))

    await sut.fetchDashboardData()

    XCTAssertNil(sut.cacheNote)
    XCTAssertEqual(dashboard.fetchStatsCallCount, 1)
    XCTAssertNotEqual(sut.stats?.schoolCount, 9)
  }
}
