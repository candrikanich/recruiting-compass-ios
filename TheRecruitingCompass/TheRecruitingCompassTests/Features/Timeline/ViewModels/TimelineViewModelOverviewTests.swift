import os
import XCTest
@testable import TheRecruitingCompass

/// ios#867 part 2: phase, status and steps come from `/api/dashboard/athlete-overview` behind
/// `FeatureKey.athleteOverview`; off, or on any failure, the three athlete routes answer as before.
@MainActor
final class TimelineViewModelOverviewTests: XCTestCase {
  nonisolated deinit {}

  private struct SecretValueError: Error, CustomStringConvertible {
    var description: String { "secret-athlete-name-12345" }
  }

  private var api: MockTimelineAPIService!
  private var auth: MockAuthManager!
  private var family: FamilyManager!
  private var reported: [Error] = []
  private var sut: TimelineViewModel!

  override func setUp() async throws {
    api = MockTimelineAPIService()
    auth = MockAuthManager()
    family = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth)
    reported = []
    sut = TimelineViewModel(
      tasksService: MockTasksService(),
      apiService: api,
      preferenceService: MockPreferenceManager(),
      authManager: auth,
      familyManager: family,
      dashboardService: MockDashboardService(),
      overviewErrorReporter: { [unowned self] in reported.append($0) }
    )
    api.stubbedPhase = .junior
    api.stubbedCanAdvance = true
    api.stubbedStatusScore = 72
    api.stubbedWhatMatters = [step("1"), step("2")]
  }

  override func tearDown() {
    sut = nil
    family = nil
    auth = nil
    api = nil
  }

  private func step(_ id: String) -> WhatMattersItem {
    WhatMattersItem(taskId: id, title: "Step \(id)", whyItMatters: "why", category: "c", priority: 1, isRequired: true)
  }

  private var routeRequests: Int { api.phaseCallCount + api.statusCallCount + api.whatMattersCallCount }

  func testEnabled_makesOneRequestAndNoneOfTheThreeRoutes() async {
    sut.isOverviewEnabled = { true }

    await sut.loadSummary()

    XCTAssertEqual(api.overviewCallCount, 1)
    XCTAssertEqual(routeRequests, 0)
  }

  func testEnabled_fillsTheSameStateTheRoutesFill() async {
    sut.isOverviewEnabled = { true }
    await sut.loadSummary()
    let overview = (sut.currentPhase, sut.canAdvancePhase, sut.statusScoreValue, sut.whatMattersItems.map(\.taskId))
    let overviewResolved = (sut.isPhaseResolved, sut.stepsFailed, sut.currentTask?.taskId)

    let routes = TimelineViewModel(
      tasksService: MockTasksService(), apiService: api, preferenceService: MockPreferenceManager(),
      authManager: auth, familyManager: family, dashboardService: MockDashboardService()
    )
    await routes.loadSummary()

    XCTAssertEqual(overview.0, routes.currentPhase)
    XCTAssertEqual(overview.1, routes.canAdvancePhase)
    XCTAssertEqual(overview.2, routes.statusScoreValue)
    XCTAssertEqual(overview.3, routes.whatMattersItems.map(\.taskId))
    XCTAssertEqual(overviewResolved.0, routes.isPhaseResolved)
    XCTAssertEqual(overviewResolved.1, routes.stepsFailed)
    XCTAssertEqual(overviewResolved.2, routes.currentTask?.taskId)
    XCTAssertEqual(overview.0, .junior)
    XCTAssertEqual(overview.3, ["1", "2"])
  }

  func testEnabled_asksForTheSelectedAthleteNotTheViewer() async {
    sut.isOverviewEnabled = { true }

    await sut.loadSummary()

    XCTAssertEqual(api.requestedAthleteIds, [family.selectedAthlete?.userId])
    XCTAssertNotNil(family.selectedAthlete?.userId)
  }

  func testDisabled_isTodaysPathWithNoOverviewRequest() async {
    sut.isOverviewEnabled = { false }

    await sut.loadSummary()

    XCTAssertEqual(api.overviewCallCount, 0)
    XCTAssertEqual([api.phaseCallCount, api.statusCallCount, api.whatMattersCallCount], [1, 1, 1])
    XCTAssertEqual(sut.currentPhase, .junior)
    XCTAssertTrue(reported.isEmpty)
  }

  func testUnwiredOwner_usesTheExistingReads() async {
    await sut.loadSummary()

    XCTAssertEqual(api.overviewCallCount, 0)
    XCTAssertEqual(routeRequests, 3)
  }

  func testOverviewFailure_fallsBackToTheRoutesAndStillFillsTheCard() async {
    sut.isOverviewEnabled = { true }
    api.shouldThrowOverview = true

    await sut.loadSummary()

    XCTAssertEqual(api.overviewCallCount, 1)
    XCTAssertEqual([api.phaseCallCount, api.statusCallCount, api.whatMattersCallCount], [1, 1, 1])
    XCTAssertEqual(sut.currentPhase, .junior)
    XCTAssertEqual(sut.whatMattersItems.map(\.taskId), ["1", "2"])
    XCTAssertTrue(sut.isPhaseResolved)
    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(reported.count, 1)
  }

  func testOverviewFailure_withTheRoutesAlsoFailing_surfacesTodaysError() async {
    sut.isOverviewEnabled = { true }
    api.shouldThrowOverview = true
    api.shouldThrowError = true

    await sut.loadSummary()

    XCTAssertEqual(sut.errorMessage, "Failed to load timeline. Please try again.")
    XCTAssertFalse(sut.isPhaseResolved)
  }

  func testCancelledOverview_isNotReportedAsAnOutage() async {
    sut.isOverviewEnabled = { true }
    api.overviewError = CancellationError()

    await sut.loadSummary()

    XCTAssertTrue(reported.isEmpty)
  }

  // MARK: - Sentry message: field paths only

  func testFallbackReport_isSentOncePerSessionPerPath() {
    let reported = OSAllocatedUnfairLock(initialState: Set<CrashReporting.DashboardFallbackPath>())
    var messages: [String] = []
    let capture: (String) -> Void = { messages.append($0) }

    CrashReporting.reportDashboardFallback(.athleteOverview, SecretValueError(), reported: reported, capture: capture)
    CrashReporting.reportDashboardFallback(.athleteOverview, SecretValueError(), reported: reported, capture: capture)
    XCTAssertEqual(messages, ["athlete overview failed: SecretValueError"])

    CrashReporting.reportDashboardFallback(.familyBootstrap, SecretValueError(), reported: reported, capture: capture)
    XCTAssertEqual(messages.count, 2)
  }

  func testFallbackReport_usesTheSessionWideLimitByDefault() {
    var messages: [String] = []
    let capture: (String) -> Void = { messages.append($0) }

    // Primes the session-wide set; other tests may already have, so only the second call is asserted on.
    CrashReporting.reportDashboardFallback(.athleteOverview, SecretValueError(), capture: capture)
    messages.removeAll()

    CrashReporting.reportDashboardFallback(.athleteOverview, SecretValueError(), capture: capture)

    XCTAssertTrue(messages.isEmpty, "a second failure on the same path in one session must not report again")
  }

  // MARK: - Expired saved token (#987)

  private func signInWithExpiredSavedToken() {
    auth.setMockSession(Session(
      accessToken: "expired", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) - 60, refreshToken: "refresh",
      user: User(id: "u1", email: "a@example.com", emailConfirmedAt: nil, createdAt: "", updatedAt: "", role: .parent)
    ))
    auth.renewedAccessToken = "renewed"
  }

  func testExpiredSavedToken_overviewSendsTheRenewedOne() async {
    sut.isOverviewEnabled = { true }
    signInWithExpiredSavedToken()

    await sut.loadSummary()

    XCTAssertEqual(api.overviewCallCount, 1)
    XCTAssertEqual(api.lastAccessToken, "renewed")
  }

  func testExpiredSavedToken_theThreeRoutesSendTheRenewedOne() async {
    sut.isOverviewEnabled = { false }
    signInWithExpiredSavedToken()

    await sut.loadSummary()

    XCTAssertEqual(routeRequests, 3)
    XCTAssertEqual(api.lastAccessToken, "renewed")
  }

  func testFailureMessage_namesTheFieldPathAndNeverTheValue() {
    let context = DecodingError.Context(
      codingPath: [
        TestCodingKey("whatMattersNow"), TestCodingKey(0), TestCodingKey("title")
      ],
      debugDescription: "Expected String but found secret-athlete-name-12345"
    )
    let message = CrashReporting.fallbackMessage("athlete overview", DecodingError.typeMismatch(String.self, context))

    XCTAssertEqual(message, "athlete overview failed: DecodingError at whatMattersNow.[0].title")
    XCTAssertFalse(message.contains("secret"))
  }

  func testFailureMessage_forAnyOtherErrorIsTheTypeOnly() {
    let message = CrashReporting.fallbackMessage("athlete overview", SecretValueError())

    XCTAssertEqual(message, "athlete overview failed: SecretValueError")
  }
}

/// A coding key for building a decoding path in a test.
struct TestCodingKey: CodingKey {
  let stringValue: String
  let intValue: Int?

  init(_ string: String) { (stringValue, intValue) = (string, nil) }
  init(_ int: Int) { (stringValue, intValue) = ("\(int)", int) }
  init?(stringValue: String) { self.init(stringValue) }
  init?(intValue: Int) { self.init(intValue) }
}
