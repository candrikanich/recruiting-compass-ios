import XCTest
@testable import TheRecruitingCompass

final class RecruitingCalendarTests: XCTestCase {
    // resolver — all 17 sports incl. gender/subdivision/null-default
    func test_resolveKey_singleAndSplitSports() {
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Baseball"), .MBA)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Softball"), .WSB)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Basketball", gender: "male"), .MBB)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Basketball", gender: "female"), .WBB)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Basketball", gender: nil), .MBB) // default men's
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Basketball", gender: "Female"), .WBB) // case-insensitive
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Lacrosse", gender: "female"), .WLA)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Golf", gender: "male"), .MGO)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Golf", gender: "female"), .otherWGOLF)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Football"), .FBS)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Football", footballSubdivision: "FCS"), .FCS)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Track & Field"), .XCTF)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Cross Country"), .XCTF)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Soccer", gender: "female"), .OTHER_WSOCCER)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Wrestling", gender: "male"), .OTHER_MWRESTLING)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Tennis"), .other)
    }
    // gymnastics gender split (women → dedicated OTHER_WGYM table; men → generic Other)
    // + beach volleyball, which has its own women's calendar
    func test_resolveKey_gymnasticsAndBeachVolleyball() {
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Gymnastics", gender: "female"), .otherWGYM)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Gymnastics", gender: "Female"), .otherWGYM) // case-insensitive
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Gymnastics", gender: "male"), .other) // men's default
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Gymnastics", gender: nil), .other) // nil → men's default
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Beach Volleyball", gender: "female"), .otherWBVB)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Beach Volleyball", gender: "male"), .otherWBVB)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Beach Volleyball"), .otherWBVB)
    }

    func test_resolveKey_volleyball_onlyMaleUsesOther() {
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Volleyball", gender: "male"), .other)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Volleyball", gender: "Male"), .other)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Volleyball", gender: "female"), .WVB)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Volleyball"), .WVB)
    }
    func test_resolveKey_unknownAndNil_returnsOther_noBaseballFallback() {
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: nil), .other)
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Quidditch"), .other)
    }
    // integrity: every key has a calendar with source+verifiedOn + non-empty periods
    func test_everyCalendarWellFormed() {
        for key in NcaaCalendarKey.allCases {
            let cal = RecruitingCalendar.calendarFor(key: key)
            // The NCAA has no beach volleyball calendar; web cites the D1 Manual.
            let host = key == .otherWBVB ? "NCAA_Division_I_Manual" : "ncaaorg.s3.amazonaws.com"
            XCTAssertTrue(cal.source.contains(host), "\(key) \(cal.source)")
            // The original pass, then the re-check of every file the NCAA replaced after it.
            XCTAssertTrue(["2026-08-23", "2026-12-29", "2026-12-30"].contains(cal.verifiedOn), "\(key) \(cal.verifiedOn)")
            for p in cal.periods {
                XCTAssertTrue(p.start <= p.end, "\(key) \(p.description)")
                XCTAssertEqual(p.start.count, 10) // yyyy-MM-dd
            }
        }
    }
    // plausibility (L3): dead/shutdown in sane months
    func test_plausibility_holidayMonths() {
        for key in NcaaCalendarKey.allCases {
            for p in RecruitingCalendar.calendarFor(key: key).periods {
                let month = Int(p.start.dropFirst(5).prefix(2))!
                if p.description.lowercased().contains("thanksgiving") { XCTAssertEqual(month, 11, "\(key)") }
                if p.description.lowercased().contains("july 4") || p.description.lowercased().contains("independence") { XCTAssertEqual(month, 7, "\(key)") }
            }
        }
    }
    // Web parity (every period/milestone field) lives in RecruitingCalendarWebParityTests.
    // sport-specificity regression (mirrors web): July-4 dead for Baseball, not Tennis
    func test_isDeadPeriod_sportSpecific() {
        XCTAssertTrue(RecruitingCalendar.isDeadPeriod("2027-07-04", sport: "Baseball", division: .d1))
        XCTAssertFalse(RecruitingCalendar.isDeadPeriod("2027-07-04", sport: "Tennis", division: .d1))
    }

    func testFootball_hasThe2027DeadPeriods() {
        for subdivision in ["FBS", "FCS"] {
            let isDead = { (date: String) in
                RecruitingCalendar.isDeadPeriod(date, sport: "Football", division: .d1, footballSubdivision: subdivision)
            }
            XCTAssertFalse(isDead("2027-01-31"), subdivision)
            XCTAssertTrue(isDead("2027-02-01"), subdivision)
            XCTAssertTrue(isDead("2027-02-28"), subdivision)
            XCTAssertFalse(isDead("2027-03-01"), subdivision)
        }
    }

    // women's gymnastics resolves to its dedicated OTHER_WGYM windows; men's gymnastics
    // and beach volleyball ride the generic Other track (no May quiet window there)
    func test_womensGymnastics_calendarWindows() {
        XCTAssertTrue(RecruitingCalendar.isDeadPeriod(
            "2026-11-10", sport: "Gymnastics", division: .d1, gender: "female"))
        XCTAssertTrue(RecruitingCalendar.isQuietPeriod(
            "2027-05-20", sport: "Gymnastics", division: .d1, gender: "female"))
        // Men's gymnastics uses the generic Other track (only the Nov signing dead window).
        XCTAssertFalse(RecruitingCalendar.isQuietPeriod(
            "2027-05-20", sport: "Gymnastics", division: .d1, gender: "male"))
        XCTAssertFalse(RecruitingCalendar.isQuietPeriod(
            "2027-05-20", sport: "Beach Volleyball", division: .d1, gender: "female"))
    }

    // grad-year milestone filter parity (web resolver.ts getUpcomingMilestones): signing-type
    // milestones only surface for graduationYear == currentYear + 3 (senior); underclassmen
    // (freshman/sophomore) never see them. Baseball's MBA calendar has a real 2026-11-11 signing
    // milestone, and `dateISO`'s year (2026) stands in for "currentYear".
    func test_upcomingMilestones_underclassman_excludesSigning() {
        let milestones = RecruitingCalendar.upcomingMilestones(
            "2026-01-01", sport: "Baseball", division: .d1, graduationYear: 2029 // freshman in January 2026
        )
        XCTAssertFalse(milestones.contains { $0.type == .signing })
    }

    private func milestoneTypes(classOf graduationYear: Int, on dateISO: String) -> Set<MilestoneType> {
        Set(RecruitingCalendar.upcomingMilestones(
            dateISO, sport: "Baseball", division: .d1, graduationYear: graduationYear, limit: 50
        ).map(\.type))
    }

    func test_upcomingMilestones_senior_getsSigningAndApplications() {
        let types = milestoneTypes(classOf: 2027, on: "2026-09-01")
        XCTAssertTrue(types.isSuperset(of: [.signing, .application]))
    }

    func test_upcomingMilestones_junior_getsApplicationsNotSigning() {
        let types = milestoneTypes(classOf: 2028, on: "2026-09-01")
        XCTAssertTrue(types.contains(.application))
        XCTAssertFalse(types.contains(.signing))
    }

    func test_upcomingMilestones_underclassmen_getTestsOnly() {
        for year in [2029, 2030] {
            XCTAssertEqual(milestoneTypes(classOf: year, on: "2026-09-01"), [.test], "class of \(year)")
        }
    }

    func test_upcomingMilestones_seniorStaysSeniorAfterNewYear() {
        XCTAssertTrue(milestoneTypes(classOf: 2027, on: "2027-01-05").contains(.application))
    }

    func test_upcomingMilestones_classMovesUpOnJuly1() {
        XCTAssertFalse(milestoneTypes(classOf: 2027, on: "2026-06-30").contains(.signing))
        XCTAssertTrue(milestoneTypes(classOf: 2027, on: "2026-07-01").contains(.signing))
    }

    func test_upcomingMilestones_noGraduationYear_unfiltered() {
        let milestones = RecruitingCalendar.upcomingMilestones(
            "2026-01-01", sport: "Baseball", division: .d1, graduationYear: nil
        )
        XCTAssertTrue(milestones.contains { $0.type == .signing })
    }
}
