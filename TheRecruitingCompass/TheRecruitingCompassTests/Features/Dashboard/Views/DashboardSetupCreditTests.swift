import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Renders the real `DashboardView` over mock services, so these fail if Home stops crediting a setup step when one of
/// the facts behind it changes. The environment's family has no family unit, which keeps realtime and the away card off.
@MainActor
final class DashboardSetupCreditTests: XCTestCase {
  nonisolated deinit {}

  private let auth = MockAuthManager()
  private let service = MockDashboardService()
  private let preferences = MockPreferenceService()
  private let videos = MockVideoLinksService()
  private let progressService = MockNuxProgressService()
  private lazy var family = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth)
  private lazy var screenFamily = FamilyManager(familyService: MockFamilyService(), authManager: auth)
  private lazy var sut = DashboardViewModel(
    authManager: auth, dashboardService: service, taskStorage: MockQuickTaskStorage(), familyManager: family,
    preferenceService: preferences, recommendationService: NoRecommendations(),
    deadlinesService: MockDeadlinesService(), videoLinksService: videos)
  private lazy var progress = NuxProgressManager(
    service: progressService, roleProvider: { .parent }, errorReporter: { _ in })
  private var window: UIWindow?
  /// Home loads progress for whoever the test host has signed in. Loading for anyone else would read as an account
  /// switch and clear what Home already credited (ios#935).
  private var homeUserId = ""

  private struct NoRecommendations: SchoolRecommendationManaging {
    func fetchRecommendations(athleteId: String, limit: Int) async throws -> [SchoolRecommendation] { [] }
    func dismissRecommendation(catalogKey: String, athleteId: String) async throws {}
  }

  override func setUp() async throws {
    while AuthManager.shared.isCheckingSession { await Task.yield() }
    homeUserId = AuthManager.shared.user?.id ?? "parent-user-1"
    service.stubbedStats = DashboardStats(
      coachCount: 0, schoolCount: 0, interactionCount: 0, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil)
  }

  override func tearDown() async throws {
    window?.isHidden = true
    window?.rootViewController = nil
    window = nil
  }

  // MARK: - Harness

  private func showHome(loadingProgress: Bool = true) async throws {
    if loadingProgress { await progress.load(userId: homeUserId) }
    let view = DashboardView(viewModel: sut, nuxProgressManager: progress)
      .environment(screenFamily)
      .environment(AuthManager.shared)
      .environment(EntitlementStore(service: MockEntitlementService()))
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(rootView: NavigationStack { view })
    window.makeKeyAndVisible()
    self.window = window
    try await waitUntil("Home loaded") { self.sut.stats != nil && !self.sut.isLoading }
    await settle()
  }

  private func waitUntil(
    _ what: String, file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool
  ) async throws {
    for _ in 0..<200 where !condition() {
      try await Task.sleep(for: .milliseconds(25))
    }
    XCTAssertTrue(condition(), what, file: file, line: line)
  }

  /// Long enough for a view update and its task to run, before asserting that nothing happened or changing a fact.
  private func settle() async {
    try? await Task.sleep(for: .milliseconds(300))
  }

  private func expectCredit(_ key: NuxChecklistKey, file: StaticString = #filePath, line: UInt = #line) async throws {
    try await waitUntil("\(key.rawValue) is credited", file: file, line: line) { progress.progress.isItemCompleted(key) }
  }

  private var offered: [String] {
    sut.nextUpContent(
      timeline: TimelineViewModel(
        tasksService: MockTasksService(), apiService: MockTimelineAPIService(),
        preferenceService: MockPreferenceManager(), authManager: auth, familyManager: family,
        dashboardService: service),
      progress: progress, isParent: true, athleteFullName: nil
    ).items.map(\.id)
  }

  // MARK: - A profile read fails (ios#889)

  private func assertDetailsOnFileAreCredited() async throws {
    try await expectCredit(.sport)
    try await expectCredit(.academics)
    XCTAssertFalse(offered.contains("setup:sport"))
    XCTAssertFalse(offered.contains("setup:academics"))
  }

  func test_onlyTheVideoReadFails_sportAndAcademicsOnFileAreStillCredited() async throws {
    preferences.stubbedPlayerDetails = PlayerDetails(graduationYear: 2028, primarySport: "Baseball", gpa: 3.5)
    videos.fetchError = URLError(.badServerResponse)

    try await showHome()

    try await assertDetailsOnFileAreCredited()
  }

  func test_onlyTheHomeLocationReadFails_sportAndAcademicsOnFileAreStillCredited() async throws {
    preferences.stubbedPlayerDetails = PlayerDetails(graduationYear: 2028, primarySport: "Baseball", gpa: 3.5)
    preferences.errorsByCategory = [.location: URLError(.badServerResponse)]

    try await showHome()

    try await assertDetailsOnFileAreCredited()
  }

  // MARK: - Saved progress can't be read

  func test_failedProgressLoad_savesNothing_thenCreditsOnceItLoads_keepingWhatWasHidden() async throws {
    let hiddenAt = Date(timeIntervalSince1970: 1_000_000)
    var saved = NuxProgress.empty
    saved.checklist.dismissedAt = hiddenAt
    saved.dismissals = ["year_plan": hiddenAt]
    saved.firstVisits = ["timeline": hiddenAt]
    progressService.stubbedProgress = saved
    progressService.shouldThrowOnFetch = true
    preferences.stubbedPlayerDetails = PlayerDetails(graduationYear: 2028, primarySport: "Baseball", gpa: 3.5)

    try await showHome()
    await progress.waitForPendingSaves()
    XCTAssertEqual(progressService.saveCallCount, 0)

    progressService.shouldThrowOnFetch = false
    await progress.load(userId: homeUserId)

    try await expectCredit(.sport)
    await progress.waitForPendingSaves()
    let last = try XCTUnwrap(progressService.lastSavedProgress)
    XCTAssertEqual(last.checklist.dismissedAt, hiddenAt)
    XCTAssertEqual(last.dismissals, ["year_plan": hiddenAt])
    XCTAssertEqual(last.firstVisits, ["timeline": hiddenAt])
  }

  // MARK: - Each fact, arriving on its own after Home is up

  private func assertCredited(_ key: NuxChecklistKey, after change: () -> Void) async throws {
    try await showHome()
    XCTAssertFalse(progress.progress.isItemCompleted(key))
    change()
    try await expectCredit(key)
  }

  func test_progressArrivingLast_creditsWhatIsAlreadyKnown() async throws {
    preferences.stubbedPlayerDetails = PlayerDetails(primarySport: "Baseball")
    // Held until Home has everything else, including any load Home starts itself.
    let gate = AsyncGate(timeout: .seconds(30))
    progressService.fetchGate = { await gate.wait() }
    let load = Task { await progress.load(userId: homeUserId) }
    let isHeld = await gate.untilEntered()
    XCTAssertTrue(isHeld)
    try await showHome(loadingProgress: false)
    XCTAssertFalse(progress.isLoaded)

    gate.open()
    await load.value

    try await expectCredit(.sport)
  }

  func test_aSportArriving_isCredited() async throws {
    try await assertCredited(.sport) { sut.athleteSport = "Baseball" }
  }

  func test_academicsArriving_areCredited() async throws {
    try await assertCredited(.academics) { sut.playerDetails = PlayerDetails(gpa: 3.5) }
  }

  func test_aSchoolArriving_isCredited() async throws {
    try await assertCredited(.firstSchool) {
      sut.stats = DashboardStats(
        coachCount: 0, schoolCount: 1, interactionCount: 0, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil)
    }
  }

  func test_aCoachArriving_isCredited() async throws {
    try await assertCredited(.firstCoach) {
      sut.stats = DashboardStats(
        coachCount: 1, schoolCount: 0, interactionCount: 0, totalOffers: 0, acceptedOffers: 0, acceptanceRate: nil)
    }
  }

  func test_aFamilyMemberArriving_isCredited() async throws {
    try await assertCredited(.inviteFamily) { screenFamily.familyMembers = family.familyMembers }
  }

  /// Only the completeness number changes here: the profile read that settles it brings no sport or academics.
  func test_completenessSettling_savesTheProfileState() async throws {
    var saved = NuxProgress.empty
    saved.profileCompletion.completedAt = Date(timeIntervalSince1970: 1_000_000)
    progressService.stubbedProgress = saved
    videos.fetchError = URLError(.badServerResponse)
    try await showHome()
    XCTAssertNotNil(progress.progress.profileCompletion.completedAt)

    videos.fetchError = nil
    await sut.fetchPlayerProfile()

    try await waitUntil("an incomplete profile clears the saved completion") {
      self.progress.progress.profileCompletion.completedAt == nil
    }
  }
}
