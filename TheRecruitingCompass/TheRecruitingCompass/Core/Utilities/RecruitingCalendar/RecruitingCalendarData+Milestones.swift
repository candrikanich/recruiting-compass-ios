import Foundation

extension RecruitingCalendarData {
    // MARK: - Generic (sport-agnostic) milestones

    /// SAT/ACT test dates, NCAA/NAIA eligibility deadlines, and college
    /// application deadlines — Swift mirror of web `utils/ncaaRecruitingCalendar.ts`
    /// (`SAT_TEST_DATES_2026` + `ACT_TEST_DATES_2026` + `NCAA_DEADLINES_2026` +
    /// `NAIA_DEADLINES_2026` + `COLLEGE_APPLICATION_DEADLINES_2026`), merged
    /// sport-agnostically the same way web's `GENERIC_MILESTONES` is merged in
    /// `resolver.ts`'s `getUpcomingMilestones`. `division` is ported byte-for-byte
    /// from web (`"D1"` for NCAA eligibility, `"NAIA"` for NAIA eligibility,
    /// `nil` == web's `"ALL"`/unscoped for everything else) and filtered by
    /// `RecruitingCalendar.upcomingMilestones` via `matchesDivision`.
    // swiftlint:disable:next line_length
    static let genericMilestones: [CalendarMilestone] = [
        // SAT_TEST_DATES_2026 (10)
        CalendarMilestone(date: "2026-03-14", title: "SAT Test Date", type: .test,
            url: "https://collegereadiness.collegeboard.org/sat/register/dates-deadlines"),
        CalendarMilestone(date: "2026-05-02", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2026-06-06", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2026-08-29", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2026-10-03", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2026-11-07", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2026-12-05", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2027-03-06", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2027-05-01", title: "SAT Test Date", type: .test),
        CalendarMilestone(date: "2027-06-05", title: "SAT Test Date", type: .test),

        // ACT_TEST_DATES_2026 (11)
        CalendarMilestone(date: "2026-02-07", title: "ACT Test Date", type: .test,
            url: "https://www.act.org/content/act/en/students/register-for-the-act.html"),
        CalendarMilestone(date: "2026-04-11", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2026-06-13", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2026-07-18", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2026-09-19", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2026-10-17", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2026-12-12", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2027-02-27", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2027-04-10", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2027-06-12", title: "ACT Test Date", type: .test),
        CalendarMilestone(date: "2027-07-10", title: "ACT Test Date", type: .test),

        // NCAA_DEADLINES_2026 (1)
        CalendarMilestone(date: "2026-04-01", title: "NCAA Eligibility Center Registration - Juniors", type: .deadline,
            url: "https://www.eligibilitycenter.org/",
            description: "Register with NCAA to begin eligibility evaluation", division: "D1"),

        // NAIA_DEADLINES_2026 (1)
        CalendarMilestone(date: "2026-09-01", title: "NAIA Eligibility Center Registration", type: .deadline,
            url: "https://www.playnaia.org/", description: "Register with NAIA eligibility center", division: "NAIA"),

        // COLLEGE_APPLICATION_DEADLINES_2026 (6, incl. FAFSA Opens)
        CalendarMilestone(date: "2026-10-01", title: "FAFSA Opens", type: .application,
            url: "https://studentaid.gov/h/apply-for-aid/fafsa",
            description: "Free Application for Federal Student Aid opens for 2027-28 school year"),
        CalendarMilestone(date: "2026-11-01", title: "Early Decision Deadline (Early)", type: .application,
            description: "Most early decision deadlines for senior fall"),
        CalendarMilestone(date: "2026-11-15", title: "Early Action Deadline", type: .application,
            description: "Most early action deadlines"),
        CalendarMilestone(date: "2027-01-01", title: "Regular Decision Deadline (Most Selective)", type: .application,
            description: "Most selective schools' regular decision deadline"),
        CalendarMilestone(date: "2027-01-15", title: "Regular Decision Deadline (Typical)", type: .application,
            description: "Most schools' regular decision deadline"),
        CalendarMilestone(date: "2027-02-01", title: "Regular Decision Deadline (Latest)", type: .application,
            description: "Latest regular decision deadlines for selective schools"),
    ]
}
