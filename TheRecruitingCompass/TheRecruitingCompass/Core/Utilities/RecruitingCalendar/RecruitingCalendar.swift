import Foundation

/// NCAA recruiting-calendar key. Each key identifies one NCAA sport calendar
/// (contact-period rules differ per sport/gender/subdivision). `.Other` covers
/// app sports that have no published NCAA recruiting calendar. Swift mirror of
/// web `utils/recruitingCalendar/types.ts` `NcaaCalendarKey` — byte-identical
/// 24-key set.
enum NcaaCalendarKey: String, CaseIterable {
    case MBA, WSB, MBB, WBB, FBS, FCS, XCTF, WVB, MGO, MLA, WLA
    case other = "Other"
    case OTHER_MSOCCER, OTHER_WSOCCER, OTHER_SWIM, OTHER_MICEHOCKEY, OTHER_WICEHOCKEY
    case OTHER_ROWING, OTHER_FIELDHOCKEY, OTHER_MWRESTLING, OTHER_WWRESTLING
    case otherWGYM = "OTHER_WGYM"
    case otherWGOLF = "OTHER_WGOLF"
    case otherWBVB = "OTHER_WBVB"
}

/// One NCAA recruiting-period window. 5-type taxonomy (spike finding): baseball
/// uses `recruitingShutdown` (stricter than `dead` — no calls/texts/
/// correspondence at all) and has no `evaluation`; basketball/football use
/// `evaluation`. Each sport's calendar uses only its real subset.
/// `description` preserves the source legend's exact term.
enum PeriodType: String, CaseIterable {
    case dead, quiet, contact, evaluation
    case recruitingShutdown = "recruiting_shutdown"
}

enum PeriodConfidence: String {
    case HIGH, MEDIUM, LOW
}

struct RecruitingPeriod {
    let type: PeriodType
    let start: String // ISO date "YYYY-MM-DD"
    let end: String // ISO date "YYYY-MM-DD"
    let description: String
    let confidence: PeriodConfidence
}

enum MilestoneType: String {
    case test, deadline
    case ncaaPeriod = "ncaa-period"
    case application, signing
}

/// Signing dates, test dates, application/eligibility deadlines.
struct CalendarMilestone {
    let date: String // ISO date "YYYY-MM-DD"
    let title: String
    let type: MilestoneType
    let url: String?
    let description: String?
    /// Division this milestone applies to, or `nil` for "applies to every division"
    /// (web's `"ALL"`/unscoped). Sport-calendar milestones are always division-scoped
    /// by calendar selection already, so they leave this `nil`. Swift mirror of web
    /// `Milestone.division` ("ALL" | "D1" | "D2" | "D3" | "NAIA").
    let division: String?

    init(
        date: String, title: String, type: MilestoneType, url: String? = nil,
        description: String? = nil, division: String? = nil
    ) {
        self.date = date
        self.title = title
        self.type = type
        self.url = url
        self.description = description
        self.division = division
    }
}

/// One NCAA calendar key's full period + milestone set, with its citation.
struct SportCalendar {
    let periods: [RecruitingPeriod]
    let milestones: [CalendarMilestone]
    let source: String // exact NCAA PDF URL this calendar was transcribed from (Layer 1)
    let verifiedOn: String // ISO date a human last verified against the source (Layer 1 CI guard)
}

/// Sport-aware NCAA recruiting-calendar registry + resolver. Swift mirror of
/// web `utils/recruitingCalendar/{calendarData,resolver}.ts` — byte-identical
/// 24 D1 calendars, resolver semantics, and query functions. Registry pattern
/// mirrors `CanonicalPositions`/`MetricRegistry`: enum namespace + static data
/// + thin static query functions.
enum RecruitingCalendar {
    /// Sports with a single NCAA recruiting calendar (no gender split).
    /// Includes three "Other"-bundle sports whose PDF enumerates real
    /// dead/quiet/recruiting_shutdown windows with no men's/women's split:
    /// Swimming (combined "Swimming and Diving" table) and the two NCAA
    /// women's-only sports Rowing and Field Hockey.
    private static let singleCalendarSports: [String: NcaaCalendarKey] = [
        "Baseball": .MBA,
        "Softball": .WSB,
        "Beach Volleyball": .otherWBVB,
        "Track & Field": .XCTF,
        "Cross Country": .XCTF,
        "Swimming": .OTHER_SWIM,
        "Rowing": .OTHER_ROWING,
        "Field Hockey": .OTHER_FIELDHOCKEY
    ]

    /// Sports with distinct men's/women's NCAA calendars. Soccer, Ice Hockey,
    /// and Wrestling are "Other"-bundle sports whose PDF enumerates separate
    /// men's/women's windows.
    static let genderSplitSports: [String: (men: NcaaCalendarKey, women: NcaaCalendarKey)] = [
        "Basketball": (.MBB, .WBB),
        "Lacrosse": (.MLA, .WLA),
        "Soccer": (.OTHER_MSOCCER, .OTHER_WSOCCER),
        "Ice Hockey": (.OTHER_MICEHOCKEY, .OTHER_WICEHOCKEY),
        "Wrestling": (.OTHER_MWRESTLING, .OTHER_WWRESTLING),
        // Only women's gymnastics has a distinct table in the "Other" bundle PDF;
        // men's gymnastics is folded into the generic "All Other Sports" default.
        "Gymnastics": (men: .other, women: .otherWGYM)
    ]

    /// The codebase's neutral sport fallback for any caller not yet wired to
    /// pass the athlete's real sport. "Tennis" has no published NCAA
    /// recruiting calendar of its own, so it resolves to the generic
    /// ``NcaaCalendarKey/Other`` track — the least-restrictive, lowest-surprise
    /// default.
    static let noSportFallback = "Tennis"

    private static func isMen(_ gender: String?) -> Bool {
        (gender ?? "").lowercased() != "female"
    }

    /// Maps an app sport (plus optional gender/football-subdivision context)
    /// to the NCAA recruiting-calendar key that governs its contact-period
    /// rules. Gender defaults to men's whenever the sport is gender-split and
    /// gender is nil/unspecified. No baseball fallback — unknown/nil sport
    /// resolves to `.Other`.
    static func resolveKey(
        sport: String?,
        gender: String? = nil,
        footballSubdivision: String? = nil
    ) -> NcaaCalendarKey {
        guard let sport else { return .other }

        if sport == "Football" {
            if footballSubdivision == "FCS" { return .FCS }
            return .FBS
        }

        if sport == "Golf" {
            return isMen(gender) ? .MGO : .otherWGOLF
        }

        // Bylaw 13.17.12 is women's volleyball only; the NCAA lists men's under "Other Division I Sports".
        // Unknown gender stays on the women's calendar, which is far more common.
        if sport == "Volleyball" {
            return gender?.lowercased() == "male" ? .other : .WVB
        }

        if let split = genderSplitSports[sport] {
            return isMen(gender) ? split.men : split.women
        }

        if let single = singleCalendarSports[sport] {
            return single
        }

        // Any remaining sport (currently: Tennis, Water Polo,
        // and anything unrecognized) has no published NCAA recruiting calendar
        // and no sport-specific windows in the "Other" bundle — falls to the
        // generic Other default.
        return .other
    }

    static func calendarFor(key: NcaaCalendarKey) -> SportCalendar {
        RecruitingCalendarData.d1Calendars[key]!
    }

    /// The `SportCalendar` that governs a sport's recruiting rules for a division, or nil when there isn't
    /// one: only D1 and D2 have a recruiting calendar, and a school with no division must not be treated as D1.
    static func calendar(
        sport: String?,
        division: Division?,
        gender: String? = nil,
        footballSubdivision: String? = nil
    ) -> SportCalendar? {
        switch division {
        case .d1:
            calendarFor(key: resolveKey(sport: sport, gender: gender, footballSubdivision: footballSubdivision))
        case .d2:
            sport == "Football" ? RecruitingCalendarData.d2Football : RecruitingCalendarData.d2AllSports
        case .d3, .naia, .juco, nil:
            nil
        }
    }

    /// `dead` and `recruiting_shutdown` both rule out meeting in person, which is what `isDeadPeriod`
    /// answers. Only a shutdown also stops calls and messages.
    private static let blockingTypes: Set<PeriodType> = [.dead, .recruitingShutdown]

    private static func isWithin(_ dateISO: String, _ period: RecruitingPeriod) -> Bool {
        dateISO >= period.start && dateISO <= period.end
    }

    /// True if `dateISO` falls within a dead (or recruiting-shutdown) period
    /// for `sport`/`division`.
    static func isDeadPeriod(
        _ dateISO: String,
        sport: String?,
        division: Division?,
        gender: String? = nil,
        footballSubdivision: String? = nil
    ) -> Bool {
        let cal = calendar(sport: sport, division: division, gender: gender, footballSubdivision: footballSubdivision)
        return cal?.periods.contains { blockingTypes.contains($0.type) && isWithin(dateISO, $0) } ?? false
    }

    /// True if `dateISO` falls within a quiet period for `sport`/`division`.
    static func isQuietPeriod(
        _ dateISO: String,
        sport: String?,
        division: Division?,
        gender: String? = nil,
        footballSubdivision: String? = nil
    ) -> Bool {
        let cal = calendar(sport: sport, division: division, gender: gender, footballSubdivision: footballSubdivision)
        return cal?.periods.contains { $0.type == .quiet && isWithin(dateISO, $0) } ?? false
    }

    /// What the dead or shutdown period on `dateISO` means, or `nil` if the day is in neither.
    static func deadPeriodMessage(
        _ dateISO: String,
        sport: String?,
        division: Division?,
        gender: String? = nil,
        footballSubdivision: String? = nil
    ) -> String? {
        let cal = calendar(sport: sport, division: division, gender: gender, footballSubdivision: footballSubdivision)
        let blocking = (cal?.periods ?? []).filter { blockingTypes.contains($0.type) }
        guard let period = strictestPeriod(in: blocking, on: dateISO) else { return nil }
        let rule = RecruitingRules.rule(for: period.type)
        return "\(rule.label). \(rule.definition)"
    }

    /// The next dead/recruiting-shutdown period starting on or after
    /// `dateISO`, or `nil` if none remain.
    static func nextDeadPeriod(
        _ dateISO: String,
        sport: String?,
        division: Division?,
        gender: String? = nil,
        footballSubdivision: String? = nil
    ) -> RecruitingPeriod? {
        let cal = calendar(sport: sport, division: division, gender: gender, footballSubdivision: footballSubdivision)
        return (cal?.periods ?? [])
            .filter { blockingTypes.contains($0.type) && $0.start >= dateISO }
            .sorted { $0.start < $1.start }
            .first
    }

    /// Same division-scoping web's `matchesDivision` uses: unscoped/"ALL" always
    /// matches; otherwise the milestone's `division` must equal the athlete's.
    private static func matchesDivision(_ milestone: CalendarMilestone, _ division: Division?) -> Bool {
        milestone.division == nil || milestone.division == division?.rawValue || milestone.division == "ALL"
    }

    /// Upcoming milestones for `sport`/`division`, filtered by future date
    /// (`>= dateISO`) and by the grade `graduationYear` puts the athlete in on that day
    /// (when provided — see ``milestoneTypes(forGrade:)``), sorted ascending.
    /// Generic milestones (SAT/ACT/FAFSA/application) are capped at `limit`
    /// (default 5); sport-calendar milestones always surface, so an athlete's
    /// signing / NCAA-period dates aren't starved out by nearer generic dates.
    static func upcomingMilestones(
        _ dateISO: String,
        sport: String?,
        division: Division?,
        gender: String? = nil,
        footballSubdivision: String? = nil,
        graduationYear: Int? = nil,
        limit: Int = 5,
        includesSportCalendar: Bool = true
    ) -> [CalendarMilestone] {
        let cal = calendar(sport: sport, division: division, gender: gender, footballSubdivision: footballSubdivision)
        let genericForDivision = RecruitingCalendarData.genericMilestones.filter { matchesDivision($0, division) }

        let allowedTypes: Set<MilestoneType>? = {
            guard let graduationYear, let today = DateFormatting.parseDateOnly(dateISO) else { return nil }
            return milestoneTypes(forGrade: GradeLevelHelper.calculateCurrentGrade(
                graduationYear: graduationYear, referenceDate: today))
        }()

        func passes(_ milestone: CalendarMilestone) -> Bool {
            guard milestone.date >= dateISO else { return false }
            if let allowedTypes { return allowedTypes.contains(milestone.type) }
            return true
        }

        // Generic milestones (SAT/ACT/FAFSA/application) are capped at `limit`;
        // sport-calendar milestones always surface so an athlete's signing / NCAA-period
        // dates aren't starved out by nearer generic dates.
        let cappedGeneric = genericForDivision.filter(passes).sorted { $0.date < $1.date }.prefix(limit)
        let sportMilestones = includesSportCalendar ? (cal?.milestones ?? []).filter(passes) : []

        // Dedup coincident entries (date+title) so a sport milestone that happens to
        // match a generic one on the same day can't double. Generics come first, so
        // they win the tie. Mirrors the web resolver's dedup key.
        var seen = Set<String>()
        return (Array(cappedGeneric) + sportMilestones)
            .filter { seen.insert("\($0.date)|\($0.title)").inserted }
            .sorted { $0.date < $1.date }
    }

    /// Milestone types worth showing each grade. Mirrors `gradeTypeFilter` in web's `resolver.ts`.
    static func milestoneTypes(forGrade grade: Int) -> Set<MilestoneType> {
        switch grade {
        case 12: [.test, .application, .signing, .ncaaPeriod]
        case 11: [.test, .deadline, .ncaaPeriod, .application]
        default: [.test, .ncaaPeriod]
        }
    }
}
