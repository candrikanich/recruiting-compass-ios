import Foundation

// Short notes for the places a family acts: writing to a coach, and planning a visit or event. They only inform.
// Nil means there's nothing worth saying, including when we don't know the school's period. Swift mirror of web
// `utils/recruitingCalendar/periodGuidance.ts`.

struct GuidanceInput: Equatable {
    var division: Division?
    var sport: String?
    var gender: String?
    var graduationYear: Int?
}

enum PeriodGuidance {
    private struct Possible {
        let current: PeriodSpan
        let calendarKey: NcaaCalendarKey?
    }

    private static let maxEventDays = 31

    /// - Parameter day: local calendar day, "yyyy-MM-dd".
    static func outreachNote(_ input: GuidanceInput, day: String) -> String? {
        let periods = possiblePeriods(input, on: day)
        guard let first = periods.first else { return nil }
        let when = isShared(periods, \.end)
            ? String(localized: "through \(PeriodCardContent.longDay(first.current.end))")
            : String(localized: "right now")

        if periods.allSatisfy({ permissions($0, on: day, input)[.message] == .no }) {
            return String(localized: """
                Coaches at this school can't call, text or email you back \(when). Save your message as a draft in \
                your email app, and send it after that.
                """)
        }
        guard periods.allSatisfy({ $0.current.type == .dead }) else { return nil }
        let note = String(localized: """
            This school is in a dead period \(when). Coaches can't talk with you in person, but the NCAA still \
            allows messages.
            """)
        // Division II lets coaches write back in any grade.
        if input.division == .d2 { return note }
        return note + " " + String(localized: "When they can write back also depends on your grade and sport.")
    }

    /// What has to be allowed for the event to work as a family expects. Nil for a type web gives no note.
    private static func neededActivity(_ type: EventType) -> CoachActivity? {
        switch type {
        case .officialVisit, .unofficialVisit, .camp: .campusTalk
        case .showcase, .game: .watch
        case .tournament: nil
        }
    }

    /// - Parameters:
    ///   - start: "yyyy-MM-dd", possibly with a time after it.
    ///   - today: local calendar day; a finished event gets no note.
    static func eventNote(
        _ input: GuidanceInput, type: EventType?, start: String?, end: String?, today: String
    ) -> String? {
        guard let type, let activity = neededActivity(type), let first = calendarDay(start) else { return nil }
        let last = calendarDay(end) ?? first
        guard last >= today else { return nil }

        for offset in 0..<maxEventDays {
            let day = RecruitingCalendar.addDays(first, offset)
            if day > last { return nil }
            let periods = possiblePeriods(input, on: day)
            guard let period = periods.first else { continue }
            let rules = periods.map { permissions($0, on: day, input) }
            if rules.allSatisfy({ $0[activity] == .no }) {
                return conflict(periods, first: period, activity: activity, day: day)
            }
            if type == .unofficialVisit, let limit = rules.first?.unofficialVisitLimit {
                return "\(limit) \(PeriodCardContent.disclaimer)"
            }
        }
        return nil
    }

    /// Every calendar the school could be on that day. Football gets both FBS and FCS because we don't store which,
    /// so a note shows only when both rule the activity out, and names a period or date only when both share it.
    /// Empty when we can't name a period for all of them.
    private static func possiblePeriods(_ input: GuidanceInput, on day: String) -> [Possible] {
        let subdivisions: [FootballSubdivision?] = input.division == .d1 && input.sport == "Football"
            ? FootballSubdivision.allCases : [nil]
        let periods = subdivisions.compactMap { subdivision -> Possible? in
            let status = RecruitingCalendar.periodStatus(
                sport: input.sport, division: input.division, gender: input.gender,
                footballSubdivision: subdivision, day: day)
            guard case .period(let current, _, let context) = status else { return nil }
            return Possible(current: current, calendarKey: context.calendarKey)
        }
        return periods.count == subdivisions.count ? periods : []
    }

    private static func permissions(_ period: Possible, on day: String, _ input: GuidanceInput) -> ActivityPermissions {
        RecruitingRules.activityPermissions(
            type: period.current.type.rawValue, day: day, calendarKey: period.calendarKey,
            graduationYear: input.graduationYear)
    }

    private static func isShared<Value: Equatable>(_ periods: [Possible], _ value: KeyPath<PeriodSpan, Value>) -> Bool {
        periods.allSatisfy { $0.current[keyPath: value] == periods.first?.current[keyPath: value] }
    }

    /// Nil unless the text starts with a four-digit-year date.
    private static func calendarDay(_ text: String?) -> String? {
        let day = String((text ?? "").prefix(10))
        return day.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) == nil ? nil : day
    }

    private static func conflict(
        _ periods: [Possible], first: Possible, activity: CoachActivity, day: String
    ) -> String {
        let current = first.current
        let rule = RecruitingRules.rule(for: current.type)
        let onDay = String(localized: "on \(PeriodCardContent.shortDay(day))")
        func limit(_ when: String) -> String {
            activity == .watch
                ? String(localized: "Coaches from this school can't come watch you compete in person \(when).")
                : String(localized: "Coaches can't talk with you in person \(when), so check the date with the school.")
        }

        // A sport's own limit can be the reason, in a period that would allow it.
        if rule.allows.contains(activity) || !isShared(periods, \.type) {
            return "\(limit(onDay)) \(PeriodCardContent.disclaimer)"
        }
        let label = rule.label.lowercased()
        let article = "aeiou".contains(label.prefix(1)) ? "an" : "a"
        let isRange = isShared(periods, \.start) && isShared(periods, \.end) && current.start != current.end
        let dates = isRange
            ? String(localized: """
                from \(PeriodCardContent.shortDay(current.start)) to \(PeriodCardContent.shortDay(current.end))
                """)
            : onDay
        let sentence = String(localized: "This school has \(article) \(label) \(dates).")
        return "\(sentence) \(limit(String(localized: "then"))) \(PeriodCardContent.disclaimer)"
    }
}
