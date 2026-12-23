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
      familyService: familyService, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService()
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
