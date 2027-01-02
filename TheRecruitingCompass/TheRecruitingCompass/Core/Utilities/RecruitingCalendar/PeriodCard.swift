import Foundation

// The words on a school's "What coaches can do right now" card. Rules and dates come from `RecruitingRules`,
// `RecruitingCalendar` and `ContactWindow`; nothing here restates them. Swift mirror of web
// `utils/recruitingCalendar/periodCard.ts` and the logic in `components/School/RecruitingPeriodCard.vue`.

/// The athlete facts the card reads. Never the viewing parent's.
struct PeriodAthlete: Equatable {
    var sport: String?
    var gender: String?
    var graduationYear: Int?
}

struct PeriodCardContent: Equatable {
    /// Asked on the card because the saved details can't say. The answer is never saved.
    enum Question: Equatable {
        case gender(sport: String)
        case subdivision

        var prompt: String {
            switch self {
            case .gender(let sport):
                String(localized: "Men's and women's \(sport.lowercased()) have different dates. Which team?")
            case .subdivision:
                String(localized: """
                    FBS and FCS football have different dates. Which is this school? If you're not sure, check its \
                    athletics site.
                    """)
            }
        }
    }

    struct Period: Equatable {
        let label: String
        let through: String
        let next: String?
        let can: [String]
        let cannot: [String]
        let notes: [String]
    }

    /// When coaches may first call or message, with the rule behind it.
    struct FirstContact: Equatable {
        let text: String
        let url: String
        /// "yyyy-MM-dd". Only set when a date is stated.
        let verifiedOn: String?
    }

    var question: Question?
    var period: Period?
    var firstContact: FirstContact?
    var message: String?
    var isSportMissing = false
    var suggestion: String?
    var sources: [RuleSource] = []

    static let disclaimer = String(localized: "Rules change. Confirm with the NCAA or the school.")
    static let outsideSeasonMessage = String(
        localized: "We don't have this season's dates yet. Check the NCAA's site for the current period.")

    static func make(
        division: Division?,
        athlete: PeriodAthlete,
        pickedGender: String? = nil,
        pickedSubdivision: FootballSubdivision? = nil,
        contactRules: [ContactWindowRule] = [],
        now: Date,
        timeZone: TimeZone = .current
    ) -> PeriodCardContent {
        let day = RecruitingCalendar.localDay(of: now, timeZone: timeZone)
        func status(gender: String?, subdivision: FootballSubdivision?) -> PeriodStatus {
            RecruitingCalendar.periodStatus(
                sport: athlete.sport, division: division, gender: gender,
                footballSubdivision: subdivision, day: day)
        }

        var content = PeriodCardContent()
        // Asked from the saved details alone, so the buttons stay up and a pick can be changed.
        content.question = question(for: status(gender: athlete.gender, subdivision: nil), sport: athlete.sport)
        var gender = athlete.gender
        if case .gender = content.question { gender = pickedGender }

        switch status(gender: gender, subdivision: pickedSubdivision) {
        case .period(let current, let next, let context):
            let contact = firstContact(
                rules: contactRules, division: division, athlete: athlete, gender: gender, now: now)
            let permissions = RecruitingRules.activityPermissions(
                type: current.type.rawValue, day: day, calendarKey: context.calendarKey,
                graduationYear: athlete.graduationYear)
            let lists = activities(permissions, messagesOpenOn: contact.opensOn)
            content.period = Period(
                label: RecruitingRules.rule(for: current.type).label,
                through: through(current),
                next: next.map { String(localized: "Next: \(describe($0))") },
                can: lists.can,
                cannot: lists.cannot,
                notes: permissions.notes)
            content.firstContact = contact.line
            content.suggestion = suggestion(permissions, end: current.end, messagesOpenOn: contact.opensOn)
            content.sources = sources(context)
        case .unlistedDay(let next, let context):
            let base = String(localized: "The NCAA doesn't set a period for this sport today.")
            content.message = next.map { base + " " + String(localized: "Next: \(describe($0)).") } ?? base
            content.suggestion = askTheCoach
            content.sources = sources(context)
        case .outsideSeason(let context):
            content.message = outsideSeasonMessage
            content.sources = sources(context)
        case .noCalendar(let division):
            content.message = RecruitingRules.divisionNote(division)
            content.suggestion = askTheCoach
            content.sources = RecruitingRules.divisionSource(division).map { [$0] } ?? []
        case .noInformation:
            content.message = RecruitingRules.divisionNote(.juco)
            content.suggestion = askTheCoach
        case .missing(.division):
            content.message = String(localized: """
                We don't know this school's division, so we can't show its recruiting period.
                """)
        case .missing(.sport):
            content.isSportMissing = true
            content.message = String(localized: "We need the athlete's sport to show this school's recruiting period.")
        case .missing(.gender), .missing(.subdivision):
            break // `question` asks.
        }
        return content
    }

    private static func question(for status: PeriodStatus, sport: String?) -> Question? {
        switch status {
        case .missing(.gender): .gender(sport: sport ?? "")
        case .missing(.subdivision): .subdivision
        default: nil
        }
    }

    // MARK: - Lists and suggestion

    /// Only `.yes` is ever listed as allowed, so a rule we don't know lands in neither list.
    static func activities(
        _ permissions: ActivityPermissions, messagesOpenOn: Date?
    ) -> (can: [String], cannot: [String]) {
        let isTooEarly = messagesOpenOn != nil && permissions[.message] == .yes
        let can = CoachActivity.allCases
            .filter { permissions[$0] == .yes && !($0 == .message && isTooEarly) }
            .map(\.label)
        let cannot = CoachActivity.allCases.compactMap { activity -> String? in
            if activity == .message, isTooEarly, let messagesOpenOn {
                return String(localized: "\(activity.label), until \(longDay(of: messagesOpenOn))")
            }
            return permissions[activity] == .no ? activity.label : nil
        }
        return (can, cannot)
    }

    private static let askTheCoach = String(localized: "Email the coach, and ask when you can talk or visit campus.")

    /// What the athlete can usefully do, given what coaches may do right now.
    static func suggestion(_ permissions: ActivityPermissions, end: String, messagesOpenOn: Date?) -> String {
        if CoachActivity.allCases.contains(where: { permissions[$0] == .unknown }) {
            return String(localized: "Ask the coach or the school what's allowed right now.")
        }
        if permissions[.message] == .no {
            return String(localized: """
                Write your message now and save it as a draft in your email app. Send it after \(shortDay(end)).
                """)
        }
        if let messagesOpenOn {
            return String(localized: """
                Email the coach so they know who you are. They can't write back until \(longDay(of: messagesOpenOn)).
                """)
        }
        if permissions[.watch] == .yes {
            return String(localized: "Email the coach your schedule, so they know when and where you compete.")
        }
        if permissions[.offCampusTalk] == .yes {
            return String(localized: "Email the coach, and ask about a good time to talk.")
        }
        if permissions[.campusTalk] == .yes {
            return String(localized: """
                Ask about visiting campus. That's the only place the NCAA lets coaches talk with athletes in person \
                right now.
                """)
        }
        return String(localized: "Send the coach an email or a text. Plan campus visits for after \(shortDay(end)).")
    }

    // MARK: - First contact

    private struct Contact {
        let line: FirstContact
        /// Set only for a date that hasn't come yet.
        var opensOn: Date?
        /// Coaches may answer now.
        var isOpen = false
    }

    private static func firstContact(
        rules: [ContactWindowRule], division: Division?, athlete: PeriodAthlete, gender: String?, now: Date
    ) -> Contact {
        if division == .d2 {
            let source = RecruitingRules.d2FirstContactSource
            return Contact(line: FirstContact(
                text: RecruitingRules.d2FirstContactText, url: source.url, verifiedOn: source.verifiedOn), isOpen: true)
        }
        let dependsOnGrade = String(localized: """
            Depends on your grade and sport. The NCAA also sets the first date coaches can contact you.
            """)
        let rulesURL = RecruitingRules.periodRulesSource.url
        // A rule that differs by gender says nothing until we know which one applies.
        let isGenderNeeded = gender != "male" && gender != "female" && rules.contains {
            $0.gender != nil && $0.division == division?.rawValue
                && $0.sport.lowercased() == athlete.sport?.lowercased()
        }
        if isGenderNeeded {
            return Contact(line: FirstContact(text: dependsOnGrade, url: rulesURL, verifiedOn: nil))
        }
        let result = ContactWindow.evaluate(rules: rules, input: ContactWindowInput(
            sport: athlete.sport, division: division?.rawValue, gender: gender,
            gradYear: athlete.graduationYear, today: now))
        let url = result.rule?.sourceUrl ?? rulesURL
        switch (result.status, result.opensOn) {
        case (.open, _):
            let text = String(localized: "Talking in person: depends on your grade and sport.")
            return Contact(line: FirstContact(text: text, url: url, verifiedOn: nil), isOpen: true)
        case (.before, let opensOn?):
            let text = String(localized: """
                For your grade and sport, coaches can't call or message you until \(longDay(of: opensOn)). \
                You can write to them first.
                """)
            return Contact(line: FirstContact(text: text, url: url, verifiedOn: result.rule?.lastVerifiedOn), opensOn: opensOn)
        default:
            return Contact(line: FirstContact(text: dependsOnGrade, url: url, verifiedOn: nil))
        }
    }

    // MARK: - After a first email

    /// What silence after a first email can mean. A date appears only when its rule has been checked,
    /// and nothing about waiting is said once coaches can answer. Mirrors web `describeNoReply`.
    static func noReplyNote(
        rules: [ContactWindowRule], division: Division?, athlete: PeriodAthlete, now: Date
    ) -> String {
        let reassurance = String(localized: "No reply doesn't always mean no interest.")
        let general = String(localized: """
            \(reassurance) Depending on your sport, grade, and division, a coach may not be allowed to answer yet.
            """)
        // Without a sport, a division-wide date could be the wrong one for them.
        guard let sport = athlete.sport, !sport.trimmingCharacters(in: .whitespaces).isEmpty else { return general }
        if division == .d2 { return reassurance }
        let contact = firstContact(
            rules: rules, division: division, athlete: athlete, gender: athlete.gender, now: now)
        if contact.isOpen { return reassurance }
        guard contact.opensOn != nil else { return general }
        return "\(reassurance) \(contact.line.text) \(disclaimer)"
    }

    // MARK: - Dates

    private static func sources(_ context: CalendarContext) -> [RuleSource] {
        let rules = RecruitingRules.periodRulesSource
        return [
            RuleSource(
                label: String(localized: "NCAA dates"),
                url: context.calendar.source, verifiedOn: context.calendar.verifiedOn),
            RuleSource(label: String(localized: "NCAA rules"), url: rules.url, verifiedOn: rules.verifiedOn)
        ]
    }

    private static func through(_ period: PeriodSpan) -> String {
        period.endsWithData
            ? String(localized: "Through at least \(longDay(period.end))")
            : String(localized: "Through \(longDay(period.end))")
    }

    private static func describe(_ next: PeriodSpan) -> String {
        let label = RecruitingRules.rule(for: next.type).label
        let start = shortDay(next.start)
        if next.endsWithData { return String(localized: "\(label), starting \(start)") }
        return next.start == next.end ? "\(label), \(start)" : String(localized: "\(label), \(start) to \(shortDay(next.end))")
    }

    // A calendar day has no time zone, so it is read and written in UTC.
    private static func format(_ day: String, _ style: Date.FormatStyle) -> String {
        guard let date = try? Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().parse(day) else {
            return day
        }
        return date.formatted(style)
    }

    private static var dayStyle: Date.FormatStyle {
        Date.FormatStyle(locale: Locale(identifier: "en_US"), calendar: Calendar(identifier: .gregorian),
                         timeZone: .gmt).month(.abbreviated).day()
    }

    /// "Dec 29"
    static func shortDay(_ day: String) -> String { format(day, dayStyle) }

    /// "Jan 6, 2027"
    static func longDay(_ day: String) -> String { format(day, dayStyle.year()) }

    private static func longDay(of date: Date) -> String { longDay(RecruitingCalendar.localDay(of: date)) }
}
