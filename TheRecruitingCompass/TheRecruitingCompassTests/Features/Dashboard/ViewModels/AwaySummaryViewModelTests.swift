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
    private(set) var visits: [(athleteId: String, today: String)] = []
    private(set) var dismissCount = 0

    func recordVisit(athleteId: String, today: String) async throws -> AwaySummary? {
      visits.append((athleteId, today))
      await gates[athleteId]?.wait()
      if let visitError { throw visitError }
      return summaries[athleteId]
    }

    func dismissSummary() async throws {
      dismissCount += 1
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
}
