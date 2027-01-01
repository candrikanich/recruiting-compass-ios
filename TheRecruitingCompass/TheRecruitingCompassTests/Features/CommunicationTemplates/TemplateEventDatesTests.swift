import XCTest
@testable import TheRecruitingCompass

private struct EventDatesFixture: Decodable {
  struct Case: Decodable {
    let name, today, startDate, written: String
    let endDate: String?
    let hasPassed: Bool
  }
  let eventDates: [Case]
}

/// How an event date is written into a message, and read back by the check before sending.
/// The cases are shared with web's `eventDates.spec.ts`.
final class TemplateEventDatesTests: XCTestCase {
  nonisolated deinit {}
  private var originalTZ: String?

  override func setUp() {
    super.setUp()
    originalTZ = ProcessInfo.processInfo.environment["TZ"]
  }

  override func tearDown() {
    if let originalTZ { setenv("TZ", originalTZ, 1) } else { unsetenv("TZ") }
    NSTimeZone.resetSystemTimeZone()
    super.tearDown()
  }

  private func event(_ start: String, end: String? = nil, id: String = "camp") -> EventLite {
    EventLite(name: "Prospect Camp", startDate: start, endDate: end, location: nil,
              city: nil, state: nil, url: nil, id: id)
  }

  private func date(_ iso: String) throws -> Date {
    try XCTUnwrap(ISO8601DateFormatter().date(from: iso))
  }

  private func warnsAsPassed(_ written: String, today: String) -> Bool {
    PreSendCheck(
      subject: "", body: "Coach Delgado,\n\nI'll be at the showcase (\(written)).", today: today,
      coachLastName: "Delgado", schoolName: "Lakeshore University", otherSchools: [], knownNames: [],
      note: nil, film: nil, looksAhead: true, notes: []
    ).issues.contains { $0.kind == "pastDate" }
  }

  func test_eventDates_matchWeb_andReadBackAsWritten() throws {
    let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "message-goal-cases", withExtension: "json"))
    let cases = try JSONDecoder().decode(EventDatesFixture.self, from: Data(contentsOf: url)).eventDates
    XCTAssertEqual(cases.count, 28)
    for testCase in cases {
      let noon = try date("\(testCase.today)T12:00:00Z")
      let written = TemplateComputed.eventDates(event(testCase.startDate, end: testCase.endDate), now: noon)
      XCTAssertEqual(written, testCase.written, testCase.name)
      XCTAssertEqual(warnsAsPassed(testCase.written, today: testCase.today), testCase.hasPassed, testCase.name)
    }
  }

  /// "Feb 29, 2027" typed by hand rolls over to Mar 1, as on web.
  func test_typedLeapDayInACommonYear_readsAsMarchFirst() {
    XCTAssertFalse(warnsAsPassed("Feb 29, 2027", today: "2027-03-01"))
    XCTAssertTrue(warnsAsPassed("Feb 29, 2027", today: "2027-03-02"))
  }

  // MARK: - Today is the athlete's own date

  /// 8:30 pm Eastern on Jan 1 is already Jan 2 in UTC, and from Jan 2 a bare "Jul 3" reads as this year.
  private func newYorkEvening() throws -> Date {
    setenv("TZ", "America/New_York", 1)
    NSTimeZone.resetSystemTimeZone()
    let evening = try date("2027-01-02T01:30:00Z")
    XCTAssertEqual(LocalDateString.today(now: evening), "2027-01-01", "the time zone did not take")
    return evening
  }

  private var july: EventLite { event("2027-07-03") }

  func test_localDate_pickerDates() throws {
    let evening = try newYorkEvening()
    XCTAssertEqual(TemplateComputed.eventDates(july, now: evening), "Jul 3, 2027")
  }

  func test_localDate_eventDetailsAndVisitDate() throws {
    let values = TemplateComputed.eventDetailValues(july, now: try newYorkEvening())
    XCTAssertEqual(values["eventDates"], "Jul 3, 2027")
    XCTAssertEqual(values["visitDate"], "Jul 3, 2027")
  }

  func test_localDate_scheduleRows() throws {
    let schedule = TemplateComputed.renderEventSchedule([july], now: try newYorkEvening())
    XCTAssertEqual(schedule, "- Jul 3, 2027 — Prospect Camp")
  }

  func test_localDate_nextEvent() throws {
    XCTAssertEqual(TemplateComputed.nextEvent([july], now: try newYorkEvening())?.dates, "Jul 3, 2027")
  }

  /// The templates' schedule and next event are built with the context, from the same moment.
  func test_localDate_builtScheduleAndNextEvent() throws {
    let derived = TemplateContextBuilder.buildDerived(
      prefs: [:], positions: [], metrics: [], events: [july], profileSlug: nil, transcriptURL: nil,
      videoPrimaryURL: nil, gradYear: nil, now: try newYorkEvening())
    XCTAssertEqual(derived["eventSchedule"], "- Jul 3, 2027 — Prospect Camp")
    XCTAssertEqual(derived["nextEventDates"], "Jul 3, 2027")
  }

  func test_filledMessage_anEventCloseToTheContextsDayHasNoYear() throws {
    var context = ResolverContext(tables: [:], prefs: [:], authored: [:], derived: [:], metrics: [],
                                  events: [], now: try date("2020-08-01T12:00:00Z"))
    context.setEvent(event("2020-09-01"))
    let values = TemplateResolver.buildValues(registry: [], context: context)
    XCTAssertEqual(values["eventDates"], "Sep 1")
    XCTAssertEqual(values["visitDate"], "Sep 1")
  }

  /// The message is filled from the moment its context was built, not from the clock.
  func test_filledMessage_datesThePickedAndNextEventFromTheContext() throws {
    let other = event("2027-07-20", id: "other")
    var context = ResolverContext(tables: [:], prefs: [:], authored: [:], derived: [:], metrics: [],
                                  events: [july, other], now: try newYorkEvening())
    context.setEvent(july)
    let values = TemplateResolver.buildValues(registry: [], context: context)
    XCTAssertEqual(values["eventDates"], "Jul 3, 2027")
    XCTAssertEqual(values["visitDate"], "Jul 3, 2027")
    XCTAssertEqual(context.derived["nextEventDates"], "Jul 20, 2027")
  }
}
