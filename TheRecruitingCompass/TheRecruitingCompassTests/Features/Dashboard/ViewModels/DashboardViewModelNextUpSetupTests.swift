import XCTest
@testable import TheRecruitingCompass

/// ios#889: a setup step whose data couldn't be read is never offered, the card says something couldn't load, and
/// "Try again" reads that data again.
@MainActor
final class DashboardViewModelNextUpSetupTests: XCTestCase {
  nonisolated deinit {}

  private let auth = MockAuthManager()
  private let service = MockDashboardService()
  private let preferences = MockPreferenceService()
  private let videos = MockVideoLinksService()
  private let progressService = MockNuxProgressService()
  private let timelineAPI = MockTimelineAPIService()
  private let familyService = MockFamilyService()
  private lazy var family = ParentViewingAthleteFixture.makeFamilyManager(
    authManager: auth, familyService: familyService)
  private lazy var sut = DashboardViewModel(
    authManager: auth, dashboardService: service, taskStorage: MockQuickTaskStorage(), familyManager: family,
    preferenceService: preferences, recommendationService: NoRecommendations(),
    deadlinesService: MockDeadlinesService(), videoLinksService: videos)
  private lazy var progress = NuxProgressManager(
    service: progressService, roleProvider: { .parent }, errorReporter: { _ in })
  private lazy var timeline = TimelineViewModel(
    tasksService: MockTasksService(), apiService: timelineAPI, preferenceService: MockPreferenceManager(),
    authManager: auth, familyManager: family, dashboardService: service)

  private struct NoRecommendations: SchoolRecommendationManaging {
    func fetchRecommendations(athleteId: String, limit: Int) async throws -> [SchoolRecommendation] { [] }
    func dismissRecommendation(catalogKey: String, athleteId: String) async throws {}
  }

  private var content: NextUpContent {
    sut.nextUpContent(timeline: timeline, progress: progress, isParent: true, athleteFullName: "Sam Rivera")
  }

  private var setupKeys: [String] {
    content.items.map(\.id).filter { $0.hasPrefix("setup:") }
  }

  private var reloads = 0

  private func retry() async {
    await sut.retryNextUp(content, progress: progress, userId: "parent-user-1") { reloads += 1 }
  }

  private func loadEverything() async {
    service.stubbedStats = DashboardStats(
      coachCount: 0, schoolCount: 0, interactionCount: 0, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil)
    await progress.load(userId: "parent-user-1")
    await sut.fetchDashboardData()
    await timeline.loadSummary()
  }

  func test_everythingRead_offersTheSetupSteps() async {
    await loadEverything()

    XCTAssertFalse(content.hasSetupFailure)
    XCTAssertTrue(setupKeys.contains("setup:first_school"))
    XCTAssertTrue(setupKeys.contains("setup:sport"))
  }

  func test_unreadableProgress_offersNoSetupStep_andRetryReadsItAgain() async {
    progressService.shouldThrowOnFetch = true
    await loadEverything()

    XCTAssertTrue(content.hasSetupFailure)
    XCTAssertEqual(setupKeys, [])
    XCTAssertNil(content.setup, "how much is done is unknown")

    progressService.shouldThrowOnFetch = false
    await retry()

    XCTAssertFalse(content.hasSetupFailure)
    XCTAssertTrue(setupKeys.contains("setup:sport"))
    XCTAssertEqual(reloads, 0, "the grade's tasks did not fail")
  }

  func test_unreadableCounts_holdBackSchoolAndCoach_andRetryReadsThemAgain() async {
    service.shouldThrowFetchStats = true
    await loadEverything()

    XCTAssertTrue(content.hasSetupFailure)
    XCTAssertFalse(setupKeys.contains("setup:first_school"))
    XCTAssertFalse(setupKeys.contains("setup:first_coach"))
    XCTAssertTrue(setupKeys.contains("setup:sport"), "what was read is still offered")

    service.shouldThrowFetchStats = false
    let fetches = service.fetchSuggestionsCallCount
    await retry()

    XCTAssertFalse(content.hasSetupFailure)
    XCTAssertTrue(setupKeys.contains("setup:first_school"))
    XCTAssertEqual(service.fetchSuggestionsCallCount, fetches + 1, "the reload reads them; no second request")
  }

  func test_unreadablePlayerDetails_holdBackSportAcademicsAndProfile_andRetryReadsThemAgain() async {
    preferences.errorToThrow = URLError(.badServerResponse)
    await loadEverything()

    XCTAssertEqual(sut.unreadableSetupSteps, [.sport, .academics, .profile80])
    XCTAssertFalse(setupKeys.contains("setup:sport"))
    XCTAssertTrue(content.hasSetupFailure)

    preferences.errorToThrow = nil
    await retry()

    XCTAssertEqual(sut.unreadableSetupSteps, [])
    XCTAssertTrue(setupKeys.contains("setup:sport"))
  }

  func test_unreadableVideoLinks_holdBackOnlyTheProfileStep() async {
    videos.fetchError = URLError(.badServerResponse)
    await loadEverything()

    XCTAssertEqual(sut.unreadableSetupSteps, [.profile80])
  }

  func test_anotherAthletesFailedRead_saysNothingAboutThisOne() async {
    videos.fetchError = URLError(.badServerResponse)
    await loadEverything()

    ParentViewingAthleteFixture.selectSecondAthlete(in: family)

    XCTAssertEqual(sut.unreadableSetupSteps, [])
  }

  func test_aCancelledProfileRead_isNotAFailure() async {
    preferences.errorToThrow = CancellationError()
    let read = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      await sut.fetchPlayerProfile()
    }
    await read.value

    XCTAssertEqual(sut.unreadableSetupSteps, [])
  }

  func test_hiddenSetupSteps_haveNothingToReport() async {
    var hidden = NuxProgress.empty
    hidden.checklist.dismissedAt = Date()
    progressService.stubbedProgress = hidden
    service.shouldThrowFetchStats = true
    await loadEverything()

    XCTAssertFalse(content.hasSetupFailure)
  }

  func test_stepsAlreadyDone_leaveNothingToReport() async {
    var done = NuxProgress.empty
    done.completeItem(.firstSchool)
    done.completeItem(.firstCoach)
    progressService.stubbedProgress = done
    service.shouldThrowFetchStats = true
    await loadEverything()

    XCTAssertFalse(content.hasSetupFailure)
  }

  func test_retryAfterFailedActionItems_readsThemAndTheTimeline_notTheWholeDashboard() async {
    service.shouldThrowFetchSuggestions = true
    await loadEverything()
    XCTAssertTrue(content.hasListFailure)
    let statsFetches = service.fetchStatsCallCount

    service.shouldThrowFetchSuggestions = false
    await retry()

    XCTAssertFalse(content.hasListFailure)
    XCTAssertEqual(reloads, 1)
    XCTAssertEqual(service.fetchStatsCallCount, statsFetches)
  }

  func test_retryWithBothKindsOfFailure_asksForActionItemsOnce() async {
    service.shouldThrowFetchSuggestions = true
    service.shouldThrowFetchStats = true
    await loadEverything()
    let fetches = service.fetchSuggestionsCallCount

    service.shouldThrowFetchSuggestions = false
    service.shouldThrowFetchStats = false
    await retry()

    XCTAssertFalse(content.hasFailure)
    XCTAssertEqual(service.fetchSuggestionsCallCount, fetches + 1)
  }

  func test_actionItemsTurnedOff_areNotListed() async {
    service.stubbedSuggestions = [.next("off")]
    await loadEverything()
    sut.widgetVisibility.widgets.actionItems = false

    XCTAssertFalse(content.items.contains { $0.id == "suggestion:off" })
  }

  // MARK: - Family members

  private func failTheFamilyReload(members: Int) async {
    familyService.stubbedMemberships = family.currentMember.map { [$0] }
    familyService.stubbedFamilyMembers = family.familyMembers
    family.familyMembers = Array(family.familyMembers.prefix(members))
    familyService.shouldSucceed = false
    await family.loadFamilyData(forceFresh: true)
  }

  func test_unreadableFamily_holdsBackTheInvite_andRetryReadsItAgain() async {
    await loadEverything()
    await failTheFamilyReload(members: 1)

    XCTAssertTrue(content.hasSetupFailure)
    XCTAssertFalse(setupKeys.contains("setup:invite_family"))
    let statsFetches = service.fetchStatsCallCount
    let familyReads = familyService.getMembershipsCallCount

    familyService.shouldSucceed = true
    await retry()

    XCTAssertEqual(familyService.getMembershipsCallCount, familyReads + 1)
    XCTAssertFalse(family.didLastReadFail)
    XCTAssertEqual(service.fetchStatsCallCount, statsFetches, "nothing else had failed")
  }

  func test_aFailedReloadWithOtherMembersAlreadyKnown_hasNothingToReport() async {
    await loadEverything()
    await failTheFamilyReload(members: 2)

    XCTAssertFalse(content.hasSetupFailure)
  }

  func test_aCancelledFamilyRead_isNotAFailure() async {
    await loadEverything()
    familyService.shouldSucceed = false
    familyService.mockError = CancellationError()

    await family.loadFamilyData(forceFresh: true)

    XCTAssertFalse(family.didLastReadFail)
  }

  func test_signingOut_forgetsAFailedFamilyRead() async {
    await loadEverything()
    await failTheFamilyReload(members: 1)

    family.reset()

    XCTAssertFalse(family.didLastReadFail)
  }

  /// A view's cancelled load is still held until it finishes; joining it would leave the athlete never loaded.
  func test_aCancelledLoad_isReplacedNotJoined() async {
    let gate = AsyncGate(blockedEntries: 1)
    service.fetchStatsGate = gate
    let first = Task { await sut.loadIfStale() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    first.cancel()

    let second = Task { await sut.loadIfStale() }
    await Task.yield()
    gate.open()
    await first.value
    await second.value

    XCTAssertEqual(service.fetchStatsCallCount, 2)
  }
}
