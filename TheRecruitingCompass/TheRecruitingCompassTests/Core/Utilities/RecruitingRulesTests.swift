import XCTest
@testable import TheRecruitingCompass

/// Mirrors web `tests/unit/utils/recruitingCalendar/periodRules.spec.ts`.
final class RecruitingRulesTests: XCTestCase {
    private func permissions(
        _ type: String, day: String = "2026-10-01", key: NcaaCalendarKey? = nil, graduationYear: Int? = nil
    ) -> [Permission] {
        let result = RecruitingRules.activityPermissions(
            type: type, day: day, calendarKey: key, graduationYear: graduationYear)
        return [result[.message], result[.campusTalk], result[.offCampusTalk], result[.watch]]
    }

    /// The chart on page 24 of the NCAA's 2026-27 Guide for the College-Bound Student-Athlete, row by row.
    func test_everyPeriodTypeMatchesTheNCAAChart() {
        let chart: [PeriodType: [Permission]] = [
            .contact: [.yes, .yes, .yes, .yes],
            .evaluation: [.yes, .yes, .no, .yes],
            .quiet: [.yes, .yes, .no, .no],
            .dead: [.yes, .no, .no, .no],
            .recruitingShutdown: [.no, .no, .no, .no],
        ]
        XCTAssertEqual(Set(chart.keys), Set(PeriodType.allCases))
        for (type, expected) in chart {
            XCTAssertEqual(permissions(type.rawValue), expected, type.rawValue)
        }
    }

    func test_anUnknownTypeIsNeverAllowed() {
        for type in ["recruiting", "", "Contact", "contact "] {
            XCTAssertNil(RecruitingRules.rule(forRawType: type), type)
            XCTAssertEqual(permissions(type, key: .WBB), [.unknown, .unknown, .unknown, .unknown], type)
        }
    }

    func test_womensBasketball_julyEvaluation_noMessagesOrCampusTalk() {
        XCTAssertEqual(permissions("evaluation", day: "2027-07-10", key: .WBB), [.no, .no, .no, .yes])
        XCTAssertEqual(permissions("evaluation", day: "2027-05-14", key: .WBB)[0], .yes)
        let july = RecruitingRules.activityPermissions(type: "evaluation", day: "2027-07-10", calendarKey: .WBB)
        XCTAssertTrue(july.isStricterThanPeriod)
        XCTAssertTrue(july.notes.joined().contains("July evaluation periods"))
    }

    func test_womensBasketball_offCampusTalkInContactPeriodIsForSeniors() {
        let talk = { (year: Int?) in
            self.permissions("contact", day: "2026-09-15", key: .WBB, graduationYear: year)[2]
        }
        XCTAssertEqual(talk(2027), .yes)
        XCTAssertEqual(talk(2028), .no)
        XCTAssertEqual(talk(nil), .no)
    }

    func test_mensLacrosse_noWatchingInsideItsWindows_firstAndLastDay() {
        let watch = { (day: String) in self.permissions("contact", day: day, key: .MLA)[3] }
        XCTAssertEqual(watch("2026-08-31"), .yes)
        XCTAssertEqual(watch("2026-09-01"), .no)
        XCTAssertEqual(watch("2026-10-31"), .no)
        XCTAssertEqual(watch("2026-11-01"), .yes)
        XCTAssertEqual(watch("2027-01-04"), .no)
        XCTAssertEqual(watch("2027-01-18"), .no)
        XCTAssertEqual(watch("2027-01-19"), .yes)
    }

    func test_mensBasketball_julyUnofficialVisitLimit() {
        let july = RecruitingRules.activityPermissions(type: "quiet", day: "2027-07-20", calendarKey: .MBB)
        XCTAssertEqual(july[.campusTalk], .yes)
        XCTAssertFalse(july.isStricterThanPeriod)
        XCTAssertTrue(july.unofficialVisitLimit?.contains("unofficial visit") == true)
    }

    func test_aLimitNeverMakesAPeriodLooser() {
        XCTAssertEqual(
            permissions("recruiting_shutdown", day: "2026-08-12", key: .WBB), [.no, .no, .no, .no])
    }

    func test_everyDivisionHasANoteAndOnlyD3AndNAIACiteTheirOwnSource() {
        for division in Division.allCases {
            XCTAssertFalse(RecruitingRules.divisionNote(division).isEmpty)
            XCTAssertEqual(
                RecruitingRules.divisionSource(division) != nil, division == .d3 || division == .naia, "\(division)")
        }
        XCTAssertTrue(RecruitingRules.divisionNote(.d2).contains("call or message you in any grade"))
    }

    func test_sourcesCarryAVerifiedDate() {
        XCTAssertEqual(RecruitingRules.periodRulesSource.verifiedOn, "2026-12-30")
        XCTAssertTrue(RecruitingRules.periodRulesSource.url.contains("fs.ncaa.org"))
        XCTAssertEqual(RecruitingRules.d2FirstContactSource.verifiedOn, "2026-12-30")
    }
}
