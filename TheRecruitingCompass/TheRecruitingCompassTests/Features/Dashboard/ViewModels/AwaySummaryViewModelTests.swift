import XCTest
@testable import TheRecruitingCompass

@MainActor
final class AwaySummaryViewModelTests: XCTestCase {
  nonisolated deinit {}

  private final class MockVisits: DashboardVisitManaging, @unchecked Sendable {
    var summaries: [String: AwaySummary] = [:]
    var gates: [String: AsyncGate] = [:]
    var visitError: Error?
    var dismissError: Error?
    var dismissGate: AsyncGate?
    /// Errors for particular 1-based visit calls, so an older request can fail while a newer one succeeds.
    var errorsByCall: [Int: Error] = [:]
    private(set) var visits: [(athleteId: String, today: String)] = []
    private(set) var dismissCount = 0

    func recordVisit(athleteId: String, today: String) async throws -> AwaySummary? {
      visits.append((athleteId, today))
      let call = visits.count
      await gates[athleteId]?.wait()
      if let error = errorsByCall[call] { throw error }
      if let visitError { throw visitError }
      return summaries[athleteId]
    }

    func dismissSummary() async throws {
      dismissCount += 1
      await dismissGate?.wait()
      if let dismissError { throw dismissError }
    }
  }

  private final class Clock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 1_797_000_000)
  }

  private let visits = MockVisits()
  private let clock = Clock()
  private var failures = 0
  private lazy var sut = AwaySummaryViewModel(
    service: visits, now: { [clock] in clock.now },
    reportFailure: { [weak self] _ in self?.failures += 1 })

  private func summary(_ emails: Int) -> AwaySummary {
    AwaySummary(
      awaySince: "2026-12-02T17:00:00Z", coachEmails: emails, familyInteractions: 0, events: 0, deadlines: 0,
      offerDeadlines: 0)
  }

  func test_visit_recordsTheAthleteAndLocalDay_andKeepsTheSummary() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    XCTAssertEqual(visits.visits.map(\.athleteId), ["a"])
    XCTAssertEqual(visits.visits.first?.today, LocalDateString.today(now: clock.now))
    XCTAssertEqual(sut.summary, summary(1))
  }

  func test_noAthlete_recordsNothing() async {
    await sut.homeAppeared(athleteId: nil)
    await sut.appBecameActive()
    XCTAssertTrue(visits.visits.isEmpty)
  }

  func test_anotherAthletesLateAnswer_neverShows() async {
    visits.summaries["a"] = summary(9)
    let gate = AsyncGate()
    visits.gates["a"] = gate
    let first = Task { await sut.homeAppeared(athleteId: "a") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await sut.homeAppeared(athleteId: "b")
    gate.open()
    await first.value
    XCTAssertNil(sut.summary)
  }

  func test_changingAthlete_clearsTheSummaryBeforeTheNewOneLoads() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    let gate = AsyncGate()
    visits.gates["b"] = gate
    let second = Task { await sut.homeAppeared(athleteId: "b") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    XCTAssertNil(sut.summary)
    gate.open()
    await second.value
  }

  func test_failure_isReportedAndShowsNothing_butACancelledOneIsNot() async {
    visits.visitError = DashboardVisitError.server(500)
    await sut.homeAppeared(athleteId: "a")
    XCTAssertNil(sut.summary)
    XCTAssertEqual(failures, 1)
    visits.visitError = CancellationError()
    await sut.homeAppeared(athleteId: "a")
    XCTAssertEqual(failures, 1)
  }

  func test_returningToTheApp_countsAfterAnHour() async {
    await sut.homeAppeared(athleteId: "a")
    clock.now += 59 * 60
    await sut.appBecameActive()
    XCTAssertEqual(visits.visits.count, 1)
    clock.now += 4 * 86_400
    await sut.appBecameActive()
    XCTAssertEqual(visits.visits.count, 2)
  }

  func test_dismiss_hidesIt_andAFailedOneBringsItBackSayingSo() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    visits.dismissError = DashboardVisitError.server(500)
    await sut.dismiss()
    XCTAssertEqual(sut.summary, summary(1))
    XCTAssertTrue(sut.dismissFailed)
    visits.dismissError = nil
    await sut.dismiss()
    XCTAssertNil(sut.summary)
    XCTAssertFalse(sut.dismissFailed)
    XCTAssertEqual(visits.dismissCount, 2)
  }

  func test_aFailedRecheck_clearsTheOldSummary() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    visits.visitError = DashboardVisitError.server(500)
    clock.now += 5 * 86_400
    await sut.appBecameActive()
    XCTAssertNil(sut.summary)
  }

  func test_aFailedRecheck_alsoForgetsAFailedDismissal() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    visits.dismissError = DashboardVisitError.server(500)
    await sut.dismiss()
    visits.visitError = DashboardVisitError.server(500)
    await sut.homeAppeared(athleteId: "a")
    XCTAssertFalse(sut.dismissFailed)
  }

  func test_aCancelledRecheck_keepsTheSummary() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    visits.visitError = URLError(.cancelled)
    await sut.homeAppeared(athleteId: "a")
    XCTAssertEqual(sut.summary, summary(1))
    XCTAssertEqual(failures, 0)
  }

  /// Leaving Home cancels the view's task; whatever the cancelled call throws says nothing about the server.
  func test_aCallThatFailsAfterItsTaskWasCancelled_keepsTheSummary() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    let gate = AsyncGate()
    visits.gates["a"] = gate
    visits.visitError = DashboardVisitError.invalidResponse
    let visit = Task { await sut.homeAppeared(athleteId: "a") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    visit.cancel()
    gate.open()
    await visit.value
    XCTAssertEqual(sut.summary, summary(1))
    XCTAssertEqual(failures, 0)
  }

  func test_anOlderRequestsFailure_leavesTheNewerAnswer() async {
    let gate = AsyncGate(blockedEntries: 1)
    visits.gates["a"] = gate
    visits.errorsByCall = [1: DashboardVisitError.server(500)]
    let older = Task { await sut.homeAppeared(athleteId: "a") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    visits.summaries["a"] = summary(2)
    await sut.homeAppeared(athleteId: "a")
    gate.open()
    await older.value
    XCTAssertEqual(sut.summary, summary(2))
  }

  func test_dismissingWhileAVisitIsInFlight_staysDismissed() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    let gate = AsyncGate()
    visits.gates["a"] = gate
    let visit = Task { await sut.homeAppeared(athleteId: "a") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await sut.dismiss()
    gate.open()
    await visit.value
    XCTAssertNil(sut.summary)
  }

  func test_aDismissalThatFailsAfterANewerVisit_doesNotBringBackTheOldCounts() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    let gate = AsyncGate()
    visits.dismissGate = gate
    visits.dismissError = DashboardVisitError.server(500)
    let dismissal = Task { await sut.dismiss() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    visits.summaries["a"] = summary(2)
    await sut.homeAppeared(athleteId: "a")
    gate.open()
    await dismissal.value
    XCTAssertEqual(sut.summary, summary(2))
    XCTAssertFalse(sut.dismissFailed)
  }

  func test_changingAthlete_forgetsAFailedDismissal() async {
    visits.summaries["a"] = summary(1)
    await sut.homeAppeared(athleteId: "a")
    visits.dismissError = DashboardVisitError.server(500)
    await sut.dismiss()
    XCTAssertTrue(sut.dismissFailed)
    await sut.homeAppeared(athleteId: "b")
    XCTAssertFalse(sut.dismissFailed)
  }
}
