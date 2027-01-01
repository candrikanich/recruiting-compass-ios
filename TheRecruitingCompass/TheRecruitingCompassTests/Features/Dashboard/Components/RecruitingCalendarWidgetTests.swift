import XCTest
@testable import TheRecruitingCompass

@MainActor
final class RecruitingCalendarWidgetTests: XCTestCase {
  nonisolated deinit {}

  func test_strictestPeriod_baseball_july4_isDead_notContact() {
    let cal = RecruitingCalendar.calendarFor(key: .MBA)
    let period = RecruitingCalendar.strictestPeriod(in: cal.periods, on: "2027-07-04")
    XCTAssertEqual(period?.type, .dead)
  }

  func test_strictestPeriod_baseball_thanksgiving_isRecruitingShutdown_notQuiet() {
    let cal = RecruitingCalendar.calendarFor(key: .MBA)
    let period = RecruitingCalendar.strictestPeriod(in: cal.periods, on: "2026-11-25")
    XCTAssertEqual(period?.type, .recruitingShutdown)
  }

  func test_strictestPeriod_showsLooserDaysTheNCAACutsOutOfStricterOnes() {
    let expected: [NcaaCalendarKey: [String: PeriodType]] = [
      .MBB: ["2027-07-07": .dead, "2027-07-08": .evaluation, "2027-07-13": .dead, "2027-07-20": .quiet],
      .WVB: ["2027-06-24": .quiet, "2027-06-25": .contact, "2027-07-06": .quiet],
      .OTHER_MWRESTLING: ["2027-07-26": .dead]
    ]
    for (key, days) in expected {
      let periods = RecruitingCalendar.calendarFor(key: key).periods
      for (day, type) in days {
        XCTAssertEqual(
          RecruitingCalendar.strictestPeriod(in: periods, on: day)?.type, type, "\(key) \(day)")
      }
    }
  }

  func test_isStale_afterSeasonEnd_true() {
    XCTAssertTrue(RecruitingCalendarWidget.isStale(todayISO: "2027-08-01"))
  }

  func test_isStale_beforeSeasonEnd_false() {
    XCTAssertFalse(RecruitingCalendarWidget.isStale(todayISO: "2027-01-01"))
  }

  private func message(
    sport: String? = "Baseball", division: Division? = .d1, gender: String? = "male",
    subdivision: FootballSubdivision? = nil, day: String = "2027-01-08"
  ) -> String? {
    let status = RecruitingCalendar.periodStatus(
      sport: sport, division: division, gender: gender, footballSubdivision: subdivision, day: day)
    return RecruitingCalendarWidget.message(for: status, sport: sport)
  }

  func test_message_everyStateWithoutAPeriodSaysWhy() {
    XCTAssertNil(message())
    XCTAssertEqual(message(division: .d3), "Division III has no recruiting calendar, but contact rules still apply.")
    XCTAssertEqual(message(division: .naia), "The NAIA has no recruiting calendar, but contact rules still apply.")
    XCTAssertEqual(message(division: .juco), "We don't have recruiting calendar information for junior colleges.")
    XCTAssertEqual(message(division: nil), "We don't know the division, so there's no recruiting calendar to show.")
    XCTAssertEqual(message(sport: nil), "Add the athlete's sport in their profile to see the recruiting calendar.")
    XCTAssertEqual(
      message(sport: "Lacrosse", gender: nil), "Men's and women's lacrosse have different dates. Which team?")
    XCTAssertEqual(message(sport: "Football"), "FBS and FCS football have different dates. Which one?")
    XCTAssertEqual(
      message(day: "2027-08-01"),
      "We don't have this season's dates yet. Check the NCAA's site for the current period.")
    XCTAssertEqual(
      message(sport: "Tennis", day: "2026-10-15"),
      "The NCAA doesn't set a period for this sport today. Next: Dead period, starting Nov 9, 2026.")
  }

  func test_message_anUnlistedDayWithNothingAfterItNamesNoNextPeriod() {
    let context = CalendarContext(calendar: RecruitingCalendar.calendarFor(key: .other), calendarKey: .other)
    XCTAssertEqual(
      RecruitingCalendarWidget.message(for: .unlistedDay(next: nil, context), sport: "Tennis"),
      "The NCAA doesn't set a period for this sport today.")
  }

  /// Home and Timeline pass no division, so this default is the calendar they show.
  func test_theWidgetShowsDivisionOneUnlessAScreenSaysOtherwise() {
    XCTAssertEqual(RecruitingCalendarWidget(sport: "Baseball", gender: "male", familyUnitId: nil).division, .d1)
  }
}
