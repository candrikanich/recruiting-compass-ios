import XCTest
@testable import TheRecruitingCompass

@MainActor
final class RecruitingCalendarWidgetTests: XCTestCase {
  nonisolated deinit {}

  func test_currentPeriod_baseball_july4_isDead_notContact() {
    let cal = RecruitingCalendar.calendar(sport: "Baseball", division: "D1")
    let period = RecruitingCalendarWidget.currentPeriod(in: cal.periods, todayISO: "2027-07-04")
    XCTAssertEqual(period?.type, .dead)
  }

  func test_currentPeriod_baseball_thanksgiving_isRecruitingShutdown_notQuiet() {
    let cal = RecruitingCalendar.calendar(sport: "Baseball", division: "D1")
    let period = RecruitingCalendarWidget.currentPeriod(in: cal.periods, todayISO: "2026-11-25")
    XCTAssertEqual(period?.type, .recruitingShutdown)
  }

  func test_currentPeriod_showsLooserDaysTheNCAACutsOutOfStricterOnes() {
    let expected: [(NcaaCalendarKey, String, PeriodType)] = [
      (.MBB, "2027-07-07", .dead),
      (.MBB, "2027-07-08", .evaluation),
      (.MBB, "2027-07-13", .dead),
      (.MBB, "2027-07-20", .quiet),
      (.WVB, "2027-06-24", .quiet),
      (.WVB, "2027-06-25", .contact),
      (.WVB, "2027-07-06", .quiet),
      (.OTHER_MWRESTLING, "2027-07-26", .dead)
    ]
    for (key, day, type) in expected {
      let periods = RecruitingCalendar.calendarFor(key: key).periods
      XCTAssertEqual(
        RecruitingCalendarWidget.currentPeriod(in: periods, todayISO: day)?.type, type, "\(key) \(day)")
    }
  }

  func test_isStale_afterSeasonEnd_true() {
    XCTAssertTrue(RecruitingCalendarWidget.isStale(todayISO: "2027-08-01"))
  }

  func test_isStale_beforeSeasonEnd_false() {
    XCTAssertFalse(RecruitingCalendarWidget.isStale(todayISO: "2027-01-01"))
  }
}
