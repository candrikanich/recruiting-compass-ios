import XCTest
@testable import TheRecruitingCompass

/// Every calendar against every period type on each side of every rule's window, so a sport's limit can't leak to
/// another sport, another period type or another day. The rows come from web's `periodRules.ts`.
final class RecruitingRulesCoverageTests: XCTestCase {
    private enum Limit: String, CaseIterable {
        case womensBasketballJuly = "during July evaluation periods"
        case womensBasketballOffCampus = "off campus only once you're a senior"
        case mensBasketballJuly = "unofficial visit in July"
        case mensLacrosse = "lacrosse coaches can't watch"
        case certainEvents = "only be allowed at certain events"
    }

    private struct Row {
        let keys: Set<NcaaCalendarKey>
        let types: Set<PeriodType>
        let windows: [ClosedRange<String>]
        let limit: Limit
    }

    private static let season = "2026-08-01"..."2027-07-31"
    private static let july = "2027-07-01"..."2027-07-31"

    private let rows = [
        Row(keys: [.WBB], types: [.evaluation], windows: [july], limit: .womensBasketballJuly),
        Row(keys: [.WBB], types: [.contact], windows: [season], limit: .womensBasketballOffCampus),
        Row(keys: [.MBB], types: [.evaluation, .quiet], windows: [july], limit: .mensBasketballJuly),
        Row(keys: [.MLA], types: [.contact],
            windows: ["2026-09-01"..."2026-10-31", "2027-01-04"..."2027-01-18"], limit: .mensLacrosse),
        Row(keys: [.MBB, .WBB, .WSB, .WLA], types: [.evaluation], windows: [season], limit: .certainEvents),
    ]

    private let days = [
        "2026-07-31", "2026-08-01", "2026-08-31", "2026-09-01", "2026-10-31", "2026-11-01", "2027-01-03",
        "2027-01-04", "2027-01-18", "2027-01-19", "2027-06-30", "2027-07-01", "2027-07-31", "2027-08-01",
    ]

    func test_eachSportLimitAppliesOnlyToItsSportPeriodAndDays() {
        let keys: [NcaaCalendarKey?] = NcaaCalendarKey.allCases.map { $0 } + [nil]
        for key in keys {
            for type in PeriodType.allCases {
                for day in days {
                    let expected = rows.filter { row in
                        key.map(row.keys.contains) == true && row.types.contains(type)
                            && row.windows.contains { $0.contains(day) }
                    }.map(\.limit)
                    let notes = RecruitingRules.activityPermissions(type: type.rawValue, day: day, calendarKey: key).notes
                    let found = notes.map { note in Limit.allCases.first { note.contains($0.rawValue) } }
                    XCTAssertEqual(found, expected, "\(key?.rawValue ?? "no calendar") \(type.rawValue) \(day)")
                }
            }
        }
    }

    private func permissions(
        _ type: PeriodType, _ day: String, _ key: NcaaCalendarKey?, graduationYear: Int? = nil
    ) -> [Permission] {
        let result = RecruitingRules.activityPermissions(
            type: type.rawValue, day: day, calendarKey: key, graduationYear: graduationYear)
        return [result[.message], result[.campusTalk], result[.offCampusTalk], result[.watch]]
    }

    func test_anotherSportKeepsThePlainChart() {
        XCTAssertEqual(permissions(.evaluation, "2027-07-10", .MBA), [.yes, .yes, .no, .yes])
        XCTAssertEqual(permissions(.contact, "2026-09-15", .MBA), [.yes, .yes, .yes, .yes])
    }

    func test_aJulyDeadPeriodStillAllowsMessagesInWomensBasketball() {
        XCTAssertEqual(permissions(.dead, "2027-07-08", .WBB), [.yes, .no, .no, .no])
    }

    func test_theSeniorExceptionStartsOnJuly1() {
        let offCampus = { (day: String) in self.permissions(.contact, day, .WBB, graduationYear: 2028)[2] }
        XCTAssertEqual(offCampus("2027-06-30"), .no)
        XCTAssertEqual(offCampus("2027-07-01"), .yes)
    }

    /// Being a senior lifts the one rule that says so, and no other sport limit.
    func test_beingASeniorLiftsOnlyTheOffCampusRule() {
        XCTAssertEqual(permissions(.evaluation, "2027-07-10", .WBB, graduationYear: 2028), [.no, .no, .no, .yes])
        XCTAssertEqual(permissions(.contact, "2026-09-15", .MLA, graduationYear: 2027), [.yes, .yes, .yes, .no])
    }

    func test_onlyMensBasketballInJulyLimitsUnofficialVisits() {
        for key in NcaaCalendarKey.allCases {
            for type in PeriodType.allCases {
                let limit = RecruitingRules.activityPermissions(type: type.rawValue, day: "2027-07-20", calendarKey: key)
                    .unofficialVisitLimit
                let row = "\(key.rawValue) \(type.rawValue)"
                XCTAssertEqual(limit != nil, key == .MBB && [.evaluation, .quiet].contains(type), row)
                if let limit { XCTAssertTrue(limit.contains("unofficial visit"), row) }
            }
        }
    }

    func test_divisionsWithoutACalendarLinkToTheirOwnRules() {
        XCTAssertEqual(RecruitingRules.divisionSource(.d3)?.url, RecruitingRules.periodRulesSource.url)
        XCTAssertEqual(
            RecruitingRules.divisionSource(.naia)?.url,
            "https://www.naia.org/wp-content/uploads/2026/05/naia_guide_college_bound_student.pdf")
        XCTAssertEqual(
            Division.allCases.map(RecruitingRules.divisionName),
            ["Division I", "Division II", "Division III", "NAIA", "Junior college"])
    }

    /// Web's `resolveCalendarKey`, for every app sport and each gender it can be saved with.
    func test_everySportResolvesToWebsCalendar() {
        typealias Keys = (male: NcaaCalendarKey, female: NcaaCalendarKey, unset: NcaaCalendarKey)
        let same = { (key: NcaaCalendarKey) -> Keys in (key, key, key) }
        let split = { (men: NcaaCalendarKey, women: NcaaCalendarKey) -> Keys in (men, women, men) }
        let expected: [String: Keys] = [
            "Baseball": same(.MBA), "Softball": same(.WSB), "Basketball": split(.MBB, .WBB), "Football": same(.FBS),
            "Soccer": split(.OTHER_MSOCCER, .OTHER_WSOCCER), "Volleyball": (.other, .WVB, .WVB),
            "Track & Field": same(.XCTF), "Cross Country": same(.XCTF), "Swimming": same(.OTHER_SWIM),
            "Golf": split(.MGO, .otherWGOLF), "Tennis": same(.other),
            "Wrestling": split(.OTHER_MWRESTLING, .OTHER_WWRESTLING), "Lacrosse": split(.MLA, .WLA),
            "Ice Hockey": split(.OTHER_MICEHOCKEY, .OTHER_WICEHOCKEY), "Field Hockey": same(.OTHER_FIELDHOCKEY),
            "Rowing": same(.OTHER_ROWING), "Water Polo": same(.other), "Gymnastics": split(.other, .otherWGYM),
            "Beach Volleyball": same(.otherWBVB),
        ]
        XCTAssertEqual(Set(expected.keys), Set(RecruitingCalendar.appSports))
        for (sport, keys) in expected {
            XCTAssertEqual(RecruitingCalendar.resolveKey(sport: sport, gender: "male"), keys.male, sport)
            XCTAssertEqual(RecruitingCalendar.resolveKey(sport: sport, gender: "Female"), keys.female, sport)
            XCTAssertEqual(RecruitingCalendar.resolveKey(sport: sport, gender: nil), keys.unset, sport)
        }
        XCTAssertEqual(RecruitingCalendar.resolveKey(sport: "Football", footballSubdivision: "FCS"), .FCS)
    }

    func test_exactlyTheSplitSportsAskForATeamInDivisionOne() {
        let ask: Set = [
            "Basketball", "Soccer", "Volleyball", "Golf", "Wrestling", "Lacrosse", "Ice Hockey", "Gymnastics",
        ]
        for sport in RecruitingCalendar.appSports {
            let status = RecruitingCalendar.periodStatus(
                sport: sport, division: .d1, footballSubdivision: .FBS, day: "2027-01-08")
            guard case .missing(let detail) = status else {
                XCTAssertFalse(ask.contains(sport), sport)
                continue
            }
            XCTAssertEqual(detail, .gender, sport)
            XCTAssertTrue(ask.contains(sport), sport)
        }
    }

    func test_aCapitalizedSavedGenderIsKnown() {
        let status = RecruitingCalendar.periodStatus(sport: "Lacrosse", division: .d1, gender: "Female", day: "2027-01-08")
        XCTAssertEqual(status.context?.calendarKey, .WLA)
    }

    /// Division II calendars aren't keyed by sport, so no Division I sport limit may apply to them.
    func test_divisionTwoCarriesNoSportCalendarKey() {
        let status = RecruitingCalendar.periodStatus(
            sport: "Basketball", division: .d2, gender: "female", day: "2027-07-10")
        XCTAssertNotNil(status.context)
        XCTAssertNil(status.context?.calendarKey)
    }

    func test_milestonesForOtherDivisionsAreLeftOut() {
        let titles = { (division: Division?) in
            RecruitingCalendar.upcomingMilestones("2026-01-01", sport: "Baseball", division: division, limit: 50)
                .map(\.title)
        }
        let ncaa = "NCAA Eligibility Center Registration - Juniors"
        let naia = "NAIA Eligibility Center Registration"
        for division in [Division.d2, .d3, .juco, nil] {
            XCTAssertFalse(titles(division).contains(ncaa), "\(String(describing: division))")
            XCTAssertFalse(titles(division).contains(naia), "\(String(describing: division))")
        }
        XCTAssertTrue(titles(.naia).contains(naia))
        XCTAssertFalse(titles(.naia).contains(ncaa))
    }

    func test_aMilestoneStillShowsOnItsOwnDayButNotAfter() {
        let titles = { (day: String) in
            RecruitingCalendar.upcomingMilestones(day, sport: "Baseball", division: .d1).map(\.title)
        }
        XCTAssertTrue(titles("2026-11-11").contains("D1/D2 Early Signing Period Opens"))
        XCTAssertFalse(titles("2026-11-12").contains("D1/D2 Early Signing Period Opens"))
    }
}
