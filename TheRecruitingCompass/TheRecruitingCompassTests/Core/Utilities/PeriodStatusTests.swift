import XCTest
@testable import TheRecruitingCompass

/// Mirrors web `tests/unit/utils/recruitingCalendar/periodStatus.spec.ts`.
final class PeriodStatusTests: XCTestCase {
    private func status(
        _ day: String, sport: String? = "Baseball", division: Division? = .d1, gender: String? = nil,
        subdivision: FootballSubdivision? = nil
    ) -> PeriodStatus {
        RecruitingCalendar.periodStatus(
            sport: sport, division: division, gender: gender, footballSubdivision: subdivision, day: day)
    }

    private func current(_ status: PeriodStatus) -> PeriodSpan? {
        if case .period(let current, _, _) = status { return current }
        return nil
    }

    private func missing(_ status: PeriodStatus) -> MissingDetail? {
        if case .missing(let detail) = status { return detail }
        return nil
    }

    func test_d1Baseball_periodsAcrossTheSeason() {
        XCTAssertEqual(current(status("2026-12-25"))?.type, .recruitingShutdown)
        XCTAssertEqual(current(status("2026-12-29"))?.type, .quiet)
        XCTAssertEqual(current(status("2027-03-01"))?.type, .contact)
    }

    func test_nestedPeriod_firstAndLastDayAndTheDaysAroundIt() {
        let types = ["2027-01-06", "2027-01-07", "2027-01-10", "2027-01-11"].map { current(status($0))?.type }
        XCTAssertEqual(types, [.quiet, .dead, .dead, .quiet])
    }

    func test_currentPeriodEndsWhereAStricterOneInterruptsIt() {
        guard case .period(let current, let next, _) = status("2026-12-29") else { return XCTFail("no period") }
        XCTAssertEqual(
            current, PeriodSpan(type: .quiet, start: "2026-12-28", end: "2027-01-06", endsWithData: false))
        XCTAssertEqual(next, PeriodSpan(type: .dead, start: "2027-01-07", end: "2027-01-10", endsWithData: false))
    }

    /// Men's basketball has a one-day dead period on May 9: the search for what's next must not step over it.
    func test_theNextPeriodCanBeASingleDayThatStartsTomorrow() {
        guard case .period(_, let next, _) = status("2027-05-08", sport: "Basketball", gender: "male") else {
            return XCTFail("no period")
        }
        XCTAssertEqual(next, PeriodSpan(type: .dead, start: "2027-05-09", end: "2027-05-09", endsWithData: false))
    }

    func test_strictestWins_thenShortest() {
        let period = { (type: PeriodType, start: String, end: String) in
            RecruitingPeriod(type: type, start: start, end: end, description: "", confidence: .HIGH)
        }
        let order: [PeriodType] = [.contact, .quiet, .evaluation, .dead, .recruitingShutdown]
        for index in order.indices.dropFirst() {
            let pair = [period(order[index], "2027-01-01", "2027-03-01"), period(order[index - 1], "2027-01-02", "2027-01-03")]
            XCTAssertEqual(RecruitingCalendar.strictestPeriod(in: pair, on: "2027-01-02")?.type, order[index])
            XCTAssertEqual(
                RecruitingCalendar.strictestPeriod(in: pair.reversed(), on: "2027-01-02")?.type, order[index])
        }
        let sameType = [period(.dead, "2027-01-01", "2027-03-01"), period(.dead, "2027-01-02", "2027-01-03")]
        XCTAssertEqual(RecruitingCalendar.strictestPeriod(in: sameType, on: "2027-01-02")?.end, "2027-01-03")
    }

    func test_lastAndFirstDaysOfData() {
        XCTAssertEqual(
            current(status("2027-07-31")),
            current(status("2027-07-31")).map {
                PeriodSpan(type: .contact, start: $0.start, end: "2027-07-31", endsWithData: true)
            })
        XCTAssertNotNil(current(status("2026-08-01")))
        for day in ["2027-08-01", "2026-07-31"] {
            guard case .outsideSeason = status(day) else { return XCTFail("\(day) should be outside the season") }
        }
    }

    func test_footballKeepsGoingBecauseItsDataRunsPastTheSeasonEnd() {
        XCTAssertEqual(current(status("2027-09-15", sport: "Football", subdivision: .FBS))?.type, .evaluation)
    }

    func test_daysTheNCAADoesNotList() {
        guard case .unlistedDay(let next, _) = status("2026-10-15", sport: "Tennis") else {
            return XCTFail("expected an unlisted day")
        }
        XCTAssertEqual(next?.type, .dead)
        XCTAssertEqual(next?.start, "2026-11-09")
        XCTAssertEqual(current(status("2026-11-10", sport: "Tennis"))?.type, .dead)
    }

    func test_divisionsWithoutACalendarNeverBorrowOne() {
        for sport in ["Baseball", "Football", nil] {
            for division in [Division.d3, .naia] {
                guard case .noCalendar(let found) = status("2026-12-25", sport: sport, division: division) else {
                    return XCTFail("\(division) should have no calendar")
                }
                XCTAssertEqual(found, division)
            }
            guard case .noInformation = status("2026-12-25", sport: sport, division: .juco) else {
                return XCTFail("JUCO should have no information")
            }
        }
        for division in [Division.d3, .naia, .juco, nil] {
            XCTAssertNil(RecruitingCalendar.calendar(sport: "Baseball", division: division))
            XCTAssertFalse(RecruitingCalendar.isDeadPeriod("2026-12-25", sport: "Baseball", division: division))
            XCTAssertFalse(RecruitingCalendar.isQuietPeriod("2026-12-29", sport: "Baseball", division: division))
            XCTAssertNil(RecruitingCalendar.nextDeadPeriod("2026-08-01", sport: "Baseball", division: division))
            XCTAssertNil(RecruitingCalendar.deadPeriodMessage("2026-12-25", sport: "Baseball", division: division))
        }
    }

    func test_divisionTwoFootballHasItsOwnCalendar() {
        XCTAssertEqual(current(status("2026-12-29", sport: "Golf", division: .d2))?.type, .contact)
        XCTAssertEqual(current(status("2026-12-29", sport: "Football", division: .d2))?.type, .dead)
    }

    /// Both football calendars list the same signing days, so they show before a subdivision is picked.
    func test_footballSigningDaysDoNotWaitForASubdivision() {
        let titles = RecruitingCalendar.upcomingMilestones(
            "2027-01-08", sport: "Football", division: .d1, limit: 50
        ).map(\.title)
        XCTAssertTrue(titles.contains("Regular (National) Signing Day (Football)"))
    }

    func test_missingDetailsAreNeverGuessed() {
        XCTAssertEqual(missing(status("2026-12-29", division: nil)), .division)
        XCTAssertEqual(missing(status("2026-12-29", sport: nil)), .sport)
        XCTAssertEqual(missing(status("2026-12-29", sport: "Curling")), .sport)
        XCTAssertEqual(missing(status("2026-12-29", sport: "Basketball")), .gender)
        XCTAssertEqual(missing(status("2026-12-29", sport: "Golf", gender: "prefer_not_to_say")), .gender)
        XCTAssertEqual(missing(status("2026-12-29", sport: "Volleyball")), .gender)
        XCTAssertEqual(missing(status("2026-12-29", sport: "Football")), .subdivision)
    }

    func test_everySportResolvesOnceItsDetailsAreKnown() {
        for day in ["2026-08-01", "2026-12-25", "2027-04-10", "2027-07-31"] {
            for sport in RecruitingCalendar.appSports {
                for gender in ["male", "female"] {
                    switch status(day, sport: sport, gender: gender, subdivision: .FCS) {
                    case .period, .unlistedDay: continue
                    default: XCTFail("\(sport) \(gender) \(day)")
                    }
                }
            }
        }
    }

    func test_theDayIsTheOneWhereTheFamilyIs() throws {
        // 03:00 UTC on Jan 11 is still Jan 10 in the US and already Jan 11 in Auckland.
        let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-01-11T03:00:00Z"))
        let day = { (zone: String) in
            RecruitingCalendar.localDay(of: instant, timeZone: TimeZone(identifier: zone) ?? .gmt)
        }
        XCTAssertEqual(day("America/New_York"), "2027-01-10")
        XCTAssertEqual(day("Pacific/Auckland"), "2027-01-11")
        XCTAssertEqual(current(status(day("America/New_York")))?.type, .dead)
        XCTAssertEqual(current(status(day("Pacific/Auckland")))?.type, .quiet)
    }

    /// No zone passed means the device's. The process zone is set to one on each side of UTC, so a fixed default
    /// can't pass on any machine.
    func test_theDayDefaultsToTheDevicesTimeZone() throws {
        let previous = getenv("TZ").map { String(cString: $0) }
        addTeardownBlock {
            if let previous { setenv("TZ", previous, 1) } else { unsetenv("TZ") }
            NSTimeZone.resetSystemTimeZone()
        }
        let cases = [
            ("America/New_York", "2027-01-11T03:00:00Z", "2027-01-10"),
            ("Pacific/Auckland", "2027-01-10T20:00:00Z", "2027-01-11")
        ]
        for (zone, time, day) in cases {
            setenv("TZ", zone, 1)
            NSTimeZone.resetSystemTimeZone()
            XCTAssertEqual(TimeZone.current.identifier, zone, "the test could not set the device zone")
            let instant = try XCTUnwrap(ISO8601DateFormatter().date(from: time))
            XCTAssertEqual(RecruitingCalendar.localDay(of: instant), day, zone)
        }
    }

    func test_addDaysCrossesADaylightSavingChange() {
        XCTAssertEqual(RecruitingCalendar.addDays("2027-03-13", 1), "2027-03-14")
        XCTAssertEqual(RecruitingCalendar.addDays("2027-03-14", 1), "2027-03-15")
        XCTAssertEqual(RecruitingCalendar.addDays("2026-11-01", -1), "2026-10-31")
    }

    func test_deadPeriodMessage_saysCallsAndMessagesAreStillAllowed() {
        let dead = RecruitingCalendar.deadPeriodMessage("2027-07-04", sport: "Baseball", division: .d1)
        XCTAssertEqual(
            dead,
            "Dead period. Coaches can't talk with you in person anywhere, even on campus, "
                + "but they can still call and message you.")
        let shutdown = RecruitingCalendar.deadPeriodMessage("2026-12-25", sport: "Baseball", division: .d1)
        XCTAssertEqual(
            shutdown,
            "Recruiting shutdown. All recruiting stops: no calls, no messages, no visits, and no talking in person.")
        XCTAssertNil(RecruitingCalendar.deadPeriodMessage("2027-03-01", sport: "Baseball", division: .d1))
    }
}
