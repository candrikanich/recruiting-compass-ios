import Foundation

// Which recruiting period a school is in on a given day, or exactly why we can't say. Nothing here falls back
// to Division I or to a men's calendar. Swift mirror of web `utils/recruitingCalendar/periodStatus.ts`.

enum FootballSubdivision: String, CaseIterable {
    case FBS, FCS
}

struct PeriodSpan: Equatable {
    let type: PeriodType
    let start: String
    let end: String
    /// Our dates stop here, so the period may really run longer.
    let endsWithData: Bool
}

struct CalendarContext {
    let calendar: SportCalendar
    /// Nil for D2, whose calendars aren't keyed by sport.
    let calendarKey: NcaaCalendarKey?
}

enum MissingDetail: Equatable {
    case division, sport, gender, subdivision
}

enum PeriodStatus {
    case period(current: PeriodSpan, next: PeriodSpan?, CalendarContext)
    /// The NCAA names no period for this day in this sport.
    case unlistedDay(next: PeriodSpan?, CalendarContext)
    /// Before or after the dates we have.
    case outsideSeason(CalendarContext)
    /// D3 and NAIA publish none.
    case noCalendar(Division)
    case noInformation
    case missing(MissingDetail)

    var context: CalendarContext? {
        switch self {
        case .period(_, _, let context), .unlistedDay(_, let context), .outsideSeason(let context): context
        case .noCalendar, .noInformation, .missing: nil
        }
    }
}

extension RecruitingCalendar {
    /// Web's `APP_SPORTS`.
    static let appSports = [
        "Baseball", "Softball", "Basketball", "Football", "Soccer", "Volleyball", "Track & Field", "Cross Country",
        "Swimming", "Golf", "Tennis", "Wrestling", "Lacrosse", "Ice Hockey", "Field Hockey", "Rowing", "Water Polo",
        "Gymnastics", "Beach Volleyball"
    ]

    /// Sports whose men and women are on different Division I calendars.
    static func needsGender(_ sport: String) -> Bool {
        genderSplitSports[sport] != nil || sport == "Golf" || sport == "Volleyball"
    }

    /// The calendar day where the family is.
    static func localDay(of date: Date, timeZone: TimeZone = .current) -> String {
        Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day().format(date)
    }

    private static func severity(_ type: PeriodType) -> Int {
        switch type {
        case .recruitingShutdown: 5
        case .dead: 4
        case .evaluation: 3
        case .quiet: 2
        case .contact: 1
        }
    }

    // Calendar days carry no time zone, so the arithmetic is done in UTC where every day is 24 hours.
    private static let utcDayStyle = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()

    private static func date(ofDay day: String) -> Date? {
        try? utcDayStyle.parse(day)
    }

    static func addDays(_ day: String, _ count: Int) -> String {
        guard let date = date(ofDay: day) else { return day }
        return utcDayStyle.format(date.addingTimeInterval(TimeInterval(count) * 86_400))
    }

    private static func length(of period: RecruitingPeriod) -> TimeInterval {
        guard let start = date(ofDay: period.start), let end = date(ofDay: period.end) else { return .infinity }
        return end.timeIntervalSince(start)
    }

    /// The calendars list a long period and then the shorter ones cut out of it, so a day can be in several.
    /// The strictest wins: showing the looser one would tell a family that contact is fine when it isn't.
    /// Ties go to the shortest.
    static func strictestPeriod(in periods: [RecruitingPeriod], on day: String) -> RecruitingPeriod? {
        periods
            .filter { $0.start <= day && day <= $0.end }
            .min { lhs, rhs in
                let (left, right) = (severity(lhs.type), severity(rhs.type))
                return left != right ? left > right : length(of: lhs) < length(of: rhs)
            }
    }

    private static func lastDayOfData(_ calendar: SportCalendar) -> String {
        calendar.periods.map(\.end).reduce(RecruitingCalendarData.seasonEnd, max)
    }

    /// The unbroken run of one period type that starts on or contains `from`.
    private static func span(in calendar: SportCalendar, from: String) -> PeriodSpan? {
        func type(on day: String) -> PeriodType? { strictestPeriod(in: calendar.periods, on: day)?.type }
        guard let spanType = type(on: from) else { return nil }

        let lastDay = lastDayOfData(calendar)
        var start = from
        while start > RecruitingCalendarData.seasonStart && type(on: addDays(start, -1)) == spanType {
            start = addDays(start, -1)
        }
        var end = from
        while end < lastDay && type(on: addDays(end, 1)) == spanType {
            end = addDays(end, 1)
        }
        return PeriodSpan(type: spanType, start: start, end: end, endsWithData: end == lastDay)
    }

    /// The first listed period that starts after `day`.
    private static func nextSpan(in calendar: SportCalendar, after day: String) -> PeriodSpan? {
        let lastDay = lastDayOfData(calendar)
        var candidate = addDays(day, 1)
        while candidate <= lastDay {
            if let found = span(in: calendar, from: candidate) { return found }
            candidate = addDays(candidate, 1)
        }
        return nil
    }

    private static func isKnownGender(_ gender: String?) -> Bool {
        ["male", "female"].contains((gender ?? "").lowercased())
    }

    /// - Parameter day: local calendar day, "yyyy-MM-dd".
    static func periodStatus(
        sport: String?,
        division: Division?,
        gender: String? = nil,
        footballSubdivision: FootballSubdivision? = nil,
        day: String
    ) -> PeriodStatus {
        guard let division else { return .missing(.division) }
        if division == .d3 || division == .naia { return .noCalendar(division) }
        if division == .juco { return .noInformation }
        guard let sport, appSports.contains(sport) else { return .missing(.sport) }
        if division == .d1 {
            if needsGender(sport) && !isKnownGender(gender) { return .missing(.gender) }
            if sport == "Football" && footballSubdivision == nil { return .missing(.subdivision) }
        }

        let subdivision = footballSubdivision?.rawValue
        guard let calendar = calendar(
            sport: sport, division: division, gender: gender, footballSubdivision: subdivision
        ) else { return .noInformation }
        let context = CalendarContext(
            calendar: calendar,
            calendarKey: division == .d1
                ? resolveKey(sport: sport, gender: gender, footballSubdivision: subdivision) : nil
        )

        if day < RecruitingCalendarData.seasonStart || day > lastDayOfData(calendar) {
            return .outsideSeason(context)
        }
        guard let current = span(in: calendar, from: day) else {
            return .unlistedDay(next: nextSpan(in: calendar, after: day), context)
        }
        return .period(current: current, next: nextSpan(in: calendar, after: current.end), context)
    }
}
