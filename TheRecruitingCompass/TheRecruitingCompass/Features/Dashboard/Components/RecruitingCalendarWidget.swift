import SwiftUI

/// Dashboard widget showing what coaches can do right now on the athlete's sport calendar, upcoming milestones,
/// a Men's/Women's or FBS/FCS choice when the profile can't tell them apart, the source-citation disclaimer
/// (L6a), and a staleness banner once the dataset's season has ended (L6b). Rules come from `RecruitingRules`.
struct RecruitingCalendarWidget: View {
  let sport: String?
  let gender: String?
  /// Whose profile this is: the athlete's family (one family is one athlete), never the viewer's own record.
  /// No default, so no screen can leave it out.
  let familyUnitId: String?
  /// Home and Timeline are about the athlete, not one school, so they show the Division I calendar.
  var division: Division? = .d1
  /// Family-scoped user deadlines to merge into the "Upcoming" list alongside
  /// NCAA-calendar milestones, so the widget shows the same unified timeline
  /// as `CalendarView`. Empty by default — callers that don't have
  /// deadlines loaded (or don't want them merged, e.g. `TimelineGuidanceView`)
  /// see unchanged, milestones-only behavior.
  var userDeadlines: [Deadline] = []
  /// Target athlete's graduation year — gates which milestone `type`s surface
  /// (e.g. signing dates are withheld from underclassmen). `nil` shows the
  /// unfiltered milestone list.
  var graduationYear: Int?
  /// Injectable "now" for the current-period / staleness / upcoming-milestone
  /// paths — defaults to the real clock. Lets tests exercise the view-level
  /// computed properties against a fixed date (mirrors the web widget's `now`).
  var now: Date = Date()
  /// Gates BOTH the internal "Recruiting Calendar" title/divider AND the
  /// widget's own standalone card chrome (padding/background/corner-radius/
  /// shadow). `false` renders bare, embeddable content only — for use inside
  /// an outer container (e.g. `CollapsibleSection`) that supplies its own
  /// title and chrome.
  var showHeader: Bool = true

  /// Neither choice starts selected: a guess would show one team's dates as the other's.
  @State private var pickedGender: String?
  @State private var pickedSubdivision: FootballSubdivision?
  /// The last family seen, kept while the id is briefly unknown so that only another athlete's id drops a pick.
  @State private var lastFamilyUnitId: String?

  private var todayISO: String {
    RecruitingCalendar.localDay(of: now)
  }

  /// What the profile alone can't answer, so the choice stays on screen after a pick.
  private var missingFromProfile: MissingDetail? {
    if case .missing(let detail) = RecruitingCalendar.periodStatus(
      sport: sport, division: division, gender: gender, day: todayISO
    ) {
      return detail
    }
    return nil
  }

  private var effectiveGender: String? {
    missingFromProfile == .gender ? pickedGender : gender
  }

  private var status: PeriodStatus {
    RecruitingCalendar.periodStatus(
      sport: sport,
      division: division,
      gender: effectiveGender,
      footballSubdivision: pickedSubdivision,
      day: todayISO
    )
  }

  private var upcomingMilestones: [CalendarMilestone] {
    let systemMilestones = RecruitingCalendar.upcomingMilestones(
      todayISO,
      sport: sport,
      division: division,
      gender: effectiveGender,
      footballSubdivision: pickedSubdivision?.rawValue,
      graduationYear: graduationYear
    )
    guard !userDeadlines.isEmpty else { return systemMilestones }

    let userMilestones = userDeadlines
      .filter { $0.deadlineDate >= todayISO }
      .map { deadline in
        CalendarMilestone(date: deadline.deadlineDate, title: deadline.label, type: .deadline)
      }

    var seen = Set<String>()
    return (systemMilestones + userMilestones)
      .filter { seen.insert("\($0.date)|\($0.title)").inserted }
      .sorted { $0.date < $1.date }
  }

  /// True once `todayISO` is past the dataset's season end — the widget
  /// shows the L6b staleness banner in this state.
  static func isStale(todayISO: String) -> Bool {
    todayISO > RecruitingCalendarData.seasonEnd
  }

  /// What to say when there is no period to show, so the widget never leaves a blank or borrows another calendar.
  static func message(for status: PeriodStatus, sport: String?) -> String? {
    let sportName = (sport ?? "").lowercased()
    switch status {
    case .period:
      return nil
    case .noCalendar(let division):
      return RecruitingRules.divisionNote(division)
    case .noInformation:
      return RecruitingRules.divisionNote(.juco)
    case .outsideSeason:
      return String(localized: "We don't have this season's dates yet. Check the NCAA's site for the current period.")
    case .unlistedDay(let next, _):
      let base = String(localized: "The NCAA doesn't set a period for this sport today.")
      guard let next else { return base }
      let label = RecruitingRules.rule(for: next.type).label
      return base + " " + String(localized: "Next: \(label), starting \(DateFormatting.isoDateString(next.start)).")
    case .missing(.division):
      return String(localized: "We don't know the division, so there's no recruiting calendar to show.")
    case .missing(.sport):
      return String(localized: "Add the athlete's sport in their profile to see the recruiting calendar.")
    case .missing(.gender):
      return String(localized: "Men's and women's \(sportName) have different dates. Which team?")
    case .missing(.subdivision):
      return String(localized: "FBS and FCS football have different dates. Which one?")
    }
  }

  var body: some View {
    let status = status
    VStack(alignment: .leading, spacing: 12) {
      if showHeader {
        Text("Recruiting calendar")
          .font(.brand(.headline))
          .accessibilityAddTraits(.isHeader)

        Divider()
      }

      if missingFromProfile == .gender {
        Picker(String(localized: "Team"), selection: $pickedGender) {
          Text("Men's").tag(String?.some("male"))
          Text("Women's").tag(String?.some("female"))
        }
        .pickerStyle(.segmented)
        .accessibilityLabel(String(localized: "Men's or Women's calendar"))
      }

      if missingFromProfile == .subdivision {
        Picker(String(localized: "Subdivision"), selection: $pickedSubdivision) {
          ForEach(FootballSubdivision.allCases, id: \.self) { subdivision in
            Text(subdivision.rawValue).tag(FootballSubdivision?.some(subdivision))
          }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel(String(localized: "FBS or FCS calendar"))
      }

      if Self.isStale(todayISO: todayISO), status.context != nil {
        staleBanner
      }

      currentPeriod(status)

      VStack(alignment: .leading, spacing: 6) {
        Text("Upcoming")
          .font(.brand(.caption))
          .foregroundStyle(Color.secondaryText)
        UpcomingMilestonesWidget(milestones: upcomingMilestones)
      }

      sources(status)
    }
    .cardChrome(enabled: showHeader)
    // A pick made for one athlete or sport must not carry over to another. Two athletes can share a sport and a
    // saved gender, so the athlete is watched too.
    .onChange(of: familyUnitId, initial: true) { _, family in
      guard let family else { return }
      if let lastFamilyUnitId, lastFamilyUnitId != family {
        pickedGender = nil
        pickedSubdivision = nil
      }
      lastFamilyUnitId = family
    }
    .onChange(of: sport) {
      pickedGender = nil
      pickedSubdivision = nil
    }
    .onChange(of: gender) {
      pickedGender = nil
    }
  }

  @ViewBuilder
  private func currentPeriod(_ status: PeriodStatus) -> some View {
    if case .period(let current, _, let context) = status, let division {
      let rule = RecruitingRules.rule(for: current.type)
      let allowed = RecruitingRules.activityPermissions(
        type: current.type.rawValue, day: todayISO,
        calendarKey: context.calendarKey, graduationYear: graduationYear
      )
      VStack(alignment: .leading, spacing: 4) {
        Text("Right now, \(RecruitingRules.divisionName(division))")
          .font(.brand(.caption))
          .foregroundStyle(Color.secondaryText)
        Text(rule.label)
          .font(.brand(.subheadline, weight: .semibold))
        ForEach(allowed.isStricterThanPeriod ? allowed.notes : [rule.definition] + allowed.notes, id: \.self) { line in
          Text(line)
            .font(.brand(.caption))
            .foregroundStyle(Color.secondaryText)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("recruiting-calendar-period")
    } else if let message = Self.message(for: status, sport: sport) {
      Text(message)
        .font(.brand(.subheadline))
        .foregroundStyle(Color.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("recruiting-calendar-message")
    }
  }

  @ViewBuilder
  private var staleBanner: some View {
    HStack(alignment: .top, spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(Color.orange)
        .accessibilityHidden(true)
      Text("""
        This calendar is for the \(RecruitingCalendarData.season) season, which has ended. \
        Dates for the next season have not been verified yet.
        """)
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
    }
    .padding(.vertical, 4)
  }

  /// The NCAA calendar the dates came from, or the rules of a division that has no calendar.
  @ViewBuilder
  private func sources(_ status: PeriodStatus) -> some View {
    if let calendar = status.context?.calendar {
      Divider()
      VStack(alignment: .leading, spacing: 4) {
        Text("Based on NCAA \(RecruitingCalendarData.season), verified \(calendar.verifiedOn) — confirm with your compliance office")
          .font(.brand(.caption2))
          .foregroundStyle(Color.secondaryText)
        if let sourceURL = URL(string: calendar.source) {
          Link(String(localized: "View source"), destination: sourceURL)
            .font(.brand(.caption2))
        }
      }
    } else if case .noCalendar(let division) = status,
              let source = RecruitingRules.divisionSource(division), let url = URL(string: source.url) {
      Divider()
      Link(source.label, destination: url)
        .font(.brand(.caption2))
    }
  }
}

private extension View {
  /// Applies the widget's standalone card chrome only when `enabled` — lets
  /// `RecruitingCalendarWidget` render bare content when embedded in an
  /// outer container that supplies its own chrome.
  @ViewBuilder
  func cardChrome(enabled: Bool) -> some View {
    if enabled {
      self
        .padding()
        .background(Color.Surface.card)
        .clipShape(.rect(cornerRadius: 12))
        .brandShadowSm()
    } else {
      self
    }
  }
}

#Preview {
  RecruitingCalendarWidget(sport: "Baseball", gender: "male", familyUnitId: nil)
    .padding()
}
