import Foundation

// What each NCAA recruiting period lets a coach do. This is the only place these rules live: views ask
// `RecruitingRules`, never the period type. Swift mirror of web `utils/recruitingCalendar/periodRules.ts`.

enum CoachActivity: CaseIterable {
    case message, campusTalk, offCampusTalk, watch

    var label: String {
        switch self {
        case .message: String(localized: "Call, text, email or DM you")
        case .campusTalk: String(localized: "Talk with you in person on their campus")
        case .offCampusTalk: String(localized: "Talk with you in person away from their campus")
        case .watch: String(localized: "Watch you compete in person or visit your school")
        }
    }
}

enum Permission: Equatable {
    case yes, no, unknown
}

struct PeriodRule: Equatable {
    let label: String
    /// One sentence, readable for a 14-year-old.
    let definition: String
    /// "Yes" means the period allows it. First-contact dates by sport, division and grade still apply on top.
    let allows: Set<CoachActivity>
}

/// Where a rule came from and the day it was last checked against it.
struct RuleSource: Equatable {
    let label: String
    let url: String
    let verifiedOn: String
}

struct ActivityPermissions: Equatable {
    let permissions: [CoachActivity: Permission]
    /// The sport forbids something the period allows, so the period's definition misleads.
    let isStricterThanPeriod: Bool
    /// Sport-specific limits in force that day, in plain words.
    let notes: [String]
    /// Why the athlete can't take an unofficial visit that day, beyond the period itself.
    let unofficialVisitLimit: String?

    subscript(activity: CoachActivity) -> Permission { permissions[activity] ?? .unknown }
}

enum RecruitingRules {
    /// The chart under "Recruiting Guidelines" in the NCAA's 2026-27 Guide for the College-Bound
    /// Student-Athlete (page 24). The NCAA serves it over http only.
    static let periodRulesSource = RuleSource(
        label: "NCAA Guide for the College-Bound Student-Athlete, page 24",
        url: "http://fs.ncaa.org/Docs/eligibility_center/Student_Resources/CBSA.pdf",
        verifiedOn: "2026-12-30"
    )

    /// Men's basketball calls its contact period a "Recruiting Period". The NCAA defines both the same way
    /// (Bylaws 13.02.5.1 and 13.02.5.3), so the calendar data stores it as `contact`.
    static func rule(for type: PeriodType) -> PeriodRule {
        switch type {
        case .contact:
            PeriodRule(
                label: String(localized: "Contact period"),
                definition: String(localized: """
                    Coaches can talk with you in person on or off their campus, watch you compete, and call or message you.
                    """),
                allows: [.message, .campusTalk, .offCampusTalk, .watch])
        case .evaluation:
            PeriodRule(
                label: String(localized: "Evaluation period"),
                definition: String(localized: """
                    Coaches can watch you compete or visit your school, but they can only talk with you in person \
                    on their own campus.
                    """),
                allows: [.message, .campusTalk, .watch])
        case .quiet:
            PeriodRule(
                label: String(localized: "Quiet period"),
                definition: String(localized: """
                    Coaches can talk with you in person only on their own campus, and they can't travel to watch you compete.
                    """),
                allows: [.message, .campusTalk])
        case .dead:
            PeriodRule(
                label: String(localized: "Dead period"),
                definition: String(localized: """
                    Coaches can't talk with you in person anywhere, even on campus, but they can still call and message you.
                    """),
                allows: [.message])
        case .recruitingShutdown:
            PeriodRule(
                label: String(localized: "Recruiting shutdown"),
                definition: String(localized: "All recruiting stops: no calls, no messages, no visits, and no talking in person."),
                allows: [])
        }
    }

    /// Nil for a type we don't know, so nobody can read it as allowed.
    static func rule(forRawType type: String) -> PeriodRule? {
        PeriodType(rawValue: type).map { rule(for: $0) }
    }

    static func divisionName(_ division: Division) -> String {
        switch division {
        case .d1: String(localized: "Division I")
        case .d2: String(localized: "Division II")
        case .d3: String(localized: "Division III")
        case .naia: String(localized: "NAIA")
        case .juco: String(localized: "Junior college")
        }
    }

    /// Division II lets coaches call and message at any time. Only in-person talks off campus wait.
    /// From the NCAA's 2026-27 Division II recruiting guide.
    static let d2FirstContactText = String(localized: """
        Coaches can call or message you in any grade. Talking in person away from their campus can't start until \
        June 15 before your junior year.
        """)

    static let d2FirstContactSource = RuleSource(
        label: "NCAA Division II recruiting guide",
        url: "https://ncaaorg.s3.amazonaws.com/compliance/recruiting/calendar/2026-27/2026-27D2REC_RecGuide.pdf",
        verifiedOn: "2026-12-30"
    )

    /// What to say about each division as a whole.
    static func divisionNote(_ division: Division) -> String {
        switch division {
        case .d1:
            String(localized: """
                Each sport has its own recruiting calendar. When coaches can first contact you depends on your grade and sport.
                """)
        case .d2:
            String(localized: "Most of the year is a contact period, with a few dead periods. \(d2FirstContactText)")
        case .d3:
            String(localized: "Division III has no recruiting calendar, but contact rules still apply.")
        case .naia:
            String(localized: "The NAIA has no recruiting calendar, but contact rules still apply.")
        case .juco:
            String(localized: "We don't have recruiting calendar information for junior colleges.")
        }
    }

    /// Only the divisions with no calendar to cite have a source of their own.
    static func divisionSource(_ division: Division) -> RuleSource? {
        switch division {
        case .d3:
            RuleSource(label: "NCAA rules", url: periodRulesSource.url, verifiedOn: periodRulesSource.verifiedOn)
        case .naia:
            RuleSource(
                label: "NAIA guide",
                url: "https://www.naia.org/wp-content/uploads/2026/05/naia_guide_college_bound_student.pdf",
                verifiedOn: "2026-12-30")
        case .d1, .d2, .juco:
            nil
        }
    }

    /// Where a sport is stricter than the period it's in. Limits only ever forbid.
    private struct SportLimit {
        let calendarKeys: Set<NcaaCalendarKey>
        let types: Set<PeriodType>
        /// Whole-day windows, inclusive.
        let windows: [(start: String, end: String)]
        let forbids: Set<CoachActivity>
        let note: String
        var exceptSeniors = false
        /// Not a coach activity, so `forbids` can't say it.
        var forbidsUnofficialVisit = false
    }

    private static let wholeSeason = [(start: "2026-08-01", end: "2027-07-31")]

    /// From the 2026-27 Division I Manual, checked 2026-12-30.
    private static let sportLimits: [SportLimit] = [
        // Bylaws 13.1.3.1.5.1 and 13.7.2.2
        SportLimit(
            calendarKeys: [.WBB], types: [.evaluation], windows: [("2027-07-01", "2027-07-31")],
            forbids: [.message, .campusTalk],
            note: String(localized: """
                In women's basketball, coaches can't call, message or talk with you or your family during July evaluation periods.
                """)),
        // Bylaws 13.1.1.1.5 and 13.17.3(b) and (d)
        SportLimit(
            calendarKeys: [.WBB], types: [.contact], windows: wholeSeason, forbids: [.offCampusTalk],
            note: String(localized: """
                In women's basketball, coaches can talk with you in person off campus only once you're a senior.
                """),
            exceptSeniors: true),
        // Bylaw 13.7.2.1
        SportLimit(
            calendarKeys: [.MBB], types: [.evaluation, .quiet], windows: [("2027-07-01", "2027-07-31")], forbids: [],
            note: String(localized: """
                In men's basketball, you can't take an unofficial visit in July unless you've signed with the school \
                or paid a deposit.
                """),
            forbidsUnofficialVisit: true),
        // Bylaw 13.17.9 and the 2026-27 men's lacrosse calendar
        SportLimit(
            calendarKeys: [.MLA], types: [.contact],
            windows: [("2026-09-01", "2026-10-31"), ("2027-01-04", "2027-01-18")], forbids: [.watch],
            note: String(localized: "Men's lacrosse coaches can't watch athletes compete during this contact period.")),
        // The "for ... events only" notes on these sports' calendars
        SportLimit(
            calendarKeys: [.MBB, .WBB, .WSB, .WLA], types: [.evaluation], windows: wholeSeason, forbids: [],
            note: String(localized: "In your sport, coaches may only be allowed at certain events. Ask the event or the school."))
    ]

    /// - Parameters:
    ///   - type: the period's raw type; one we don't know allows nothing and says `.unknown`.
    ///   - day: local calendar day, "yyyy-MM-dd".
    static func activityPermissions(
        type: String,
        day: String,
        calendarKey: NcaaCalendarKey? = nil,
        graduationYear: Int? = nil
    ) -> ActivityPermissions {
        let periodType = PeriodType(rawValue: type)
        let limits = sportLimits.filter { limit in
            guard let calendarKey, let periodType else { return false }
            return limit.calendarKeys.contains(calendarKey)
                && limit.types.contains(periodType)
                && limit.windows.contains { $0.start <= day && day <= $0.end }
                && !(limit.exceptSeniors && isSenior(graduationYear, on: day))
        }
        let allows = rule(forRawType: type)?.allows
        let permissions = CoachActivity.allCases.map { activity -> (CoachActivity, Permission) in
            guard let allows else { return (activity, .unknown) }
            let isForbidden = limits.contains { $0.forbids.contains(activity) }
            return (activity, allows.contains(activity) && !isForbidden ? .yes : .no)
        }
        return ActivityPermissions(
            permissions: Dictionary(uniqueKeysWithValues: permissions),
            isStricterThanPeriod: limits.contains { !$0.forbids.isEmpty },
            notes: limits.map(\.note),
            unofficialVisitLimit: limits.first(where: \.forbidsUnofficialVisit)?.note
        )
    }

    private static func isSenior(_ graduationYear: Int?, on day: String) -> Bool {
        guard let graduationYear, let date = DateFormatting.parseDateOnly(day) else { return false }
        return GradeLevelHelper.calculateCurrentGrade(graduationYear: graduationYear, referenceDate: date) == 12
    }
}
