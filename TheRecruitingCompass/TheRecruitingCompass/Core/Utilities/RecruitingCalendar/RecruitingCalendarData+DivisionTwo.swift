import Foundation

extension RecruitingCalendarData {
    // MARK: - D2 — "All Other Sports" track

    static let d2AllSports = SportCalendar(
        periods: [
            RecruitingPeriod(type: .contact, start: "2026-08-01", end: "2026-11-08",
                description: "Contact Period", confidence: .HIGH),
            RecruitingPeriod(type: .dead, start: "2026-11-09", end: "2026-11-11",
                description: "Signing Date Dead Period, Nov 9 @ 7 AM – Nov 11 @ 7 AM (effective noon-agnostic, rounded to the day). For all other high school prospective student-athletes",
                confidence: .HIGH),
            RecruitingPeriod(type: .contact, start: "2026-11-12", end: "2027-07-31",
                description: "Contact Period", confidence: .HIGH),
        ],
        milestones: [],
        source: "\(bucket)/\(season)D2Rec_RecruitingCalendar_AllSports.pdf",
        verifiedOn: contactVerifiedOn
    )

    // MARK: - D2 football, which the NCAA publishes separately

    static let d2Football = SportCalendar(
        periods: [
            RecruitingPeriod(type: .contact, start: "2026-08-01", end: "2026-12-21",
                description: "Contact Period", confidence: .HIGH),
            RecruitingPeriod(type: .dead, start: "2026-12-22", end: "2027-01-01",
                description: "Dead Period", confidence: .HIGH),
            RecruitingPeriod(type: .contact, start: "2027-01-02", end: "2027-01-31",
                description: "Contact Period", confidence: .HIGH),
            RecruitingPeriod(type: .dead, start: "2027-02-01", end: "2027-02-03",
                description: "Signing Date Dead Period, Feb 1 @ 7 AM – Feb 3 @ 7 AM (rounded to the day)", confidence: .HIGH),
            RecruitingPeriod(type: .contact, start: "2027-02-04", end: "2027-02-14",
                description: "Contact Period", confidence: .HIGH),
            RecruitingPeriod(type: .dead, start: "2027-02-15", end: "2027-02-17",
                description: "Dead Period", confidence: .HIGH),
            RecruitingPeriod(type: .contact, start: "2027-02-18", end: "2027-05-28",
                description: "Contact Period", confidence: .HIGH),
            RecruitingPeriod(type: .dead, start: "2027-05-29", end: "2027-05-31",
                description: "Dead Period", confidence: .HIGH),
            RecruitingPeriod(type: .contact, start: "2027-06-01", end: "2027-07-31",
                description: "Contact Period", confidence: .HIGH),
        ],
        milestones: [],
        source: "\(bucket)/\(season)D2Rec_RecruitingCalendar_AllSports.pdf",
        verifiedOn: contactVerifiedOn
    )
}
