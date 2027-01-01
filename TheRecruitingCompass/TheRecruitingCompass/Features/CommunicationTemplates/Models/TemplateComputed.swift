import Foundation

/// COMPUTED formatters — 1:1 port of the web `COMPUTED` map + metrics/event helpers
/// (utils/templateResolver.ts). Scalars + metrics register into `TemplateResolver.computed`;
/// event helpers feed `TemplateContextBuilder.buildDerived`.
enum TemplateComputed {
  private static func s(_ v: String?) -> String? {
    guard let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
    return t
  }
  private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                               "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  /// US 10-digit phone → "(216) 534-8996" (also handles a leading country-code 1);
  /// anything else is returned trimmed and unchanged. Mirrors web `formatUsPhone`.
  static func usPhone(_ raw: String?) -> String? {
    guard let raw = s(raw) else { return nil }
    let digits = raw.filter(\.isNumber)
    let core: String
    if digits.count == 11, digits.hasPrefix("1") { core = String(digits.dropFirst()) }
    else if digits.count == 10 { core = digits }
    else { return raw }
    let area = core.prefix(3)
    let mid = core.dropFirst(3).prefix(3)
    let last = core.dropFirst(6)
    return "(\(area)) \(mid)-\(last)"
  }

  private static func utcCalendar() -> Calendar {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    return cal
  }

  /// Timed/measured sports talk about PRs; everything else about stats. Matches the picker
  /// names ("Track & Field", "Cross Country", "Swimming") and free-text variants; an unknown
  /// sport reads "stats". Mirrors web `statsLabelForSport` (utils/templateResolver.ts).
  static func statsLabel(forSport sport: String?) -> String {
    guard let sport = s(sport) else { return "stats" }
    let isPRSport = sport.range(of: #"track|cross[\s-]?country|swim"#,
                                options: [.regularExpression, .caseInsensitive]) != nil
    return isPRSport ? "personal records" : "stats"
  }

  // MARK: - Scalars

  static let scalars: [String: @Sendable (ResolverContext) -> String?] = [
    "statsLabel": { c in statsLabel(forSport: c.derived["sport"] ?? c.prefs["primary_sport"]) },
    "playerFirstName": { c in
      guard let full = s(c.tables["users"]?["full_name"]) else { return nil }
      return full.split(whereSeparator: { $0.isWhitespace }).first.map(String.init)
    },
    "height": { c in
      guard let raw = c.prefs["height_inches"], let d = Double(raw) else { return nil }
      let n = Int(d)
      return "\(n / 12)'\(n % 12)\""
    },
    "weight": { c in
      guard let w = s(c.prefs["weight_lbs"]) else { return nil }
      return "\(w) lbs"
    },
    "hometown": { c in
      let parts = ["city", "state"].compactMap { s(c.locationPrefs[$0]) }
      return parts.isEmpty ? nil : parts.joined(separator: ", ")
    },
    "coachSalutation": { c in
      guard let last = s(c.tables["coaches"]?["last_name"]) else { return nil }
      return CoachSalutation.text(lastName: last)
    },
    "schoolShortName": { c in
      guard let name = s(c.tables["schools"]?["name"]) else { return nil }
      let stripped = name.replacingOccurrences(
        of: #"\s+(University|College)$"#, with: "",
        options: [.regularExpression, .caseInsensitive]
      ).trimmingCharacters(in: .whitespaces)
      return stripped.isEmpty ? name.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) : stripped
    },
    // Optional completion sentence — renders only when the school's recruiting
    // questionnaire is marked complete. Returns nil otherwise; `renderClean`
    // strips the unresolved optional token so the surrounding line collapses.
    // Mirrors web `COMPUTED.questionnaireNote` (utils/templateResolver.ts). The
    // trailing space keeps the following sentence spaced when present.
    "questionnaireNote": { c in
      c.tables["schools"]?["questionnaire_completed"] == "true"
        ? "I've completed your recruiting questionnaire. "
        : nil
    },
    "testLabel": { c in
      if s(c.prefs["act_score"]) != nil { return "ACT" }
      if s(c.prefs["sat_score"]) != nil { return "SAT" }
      return nil
    },
    "testScore": { c in
      s(c.prefs["act_score"]) ?? s(c.prefs["sat_score"])
    },
    "seasonLabel": { c in
      let m = utcCalendar().component(.month, from: c.now) - 1   // 0-indexed to match JS getUTCMonth()
      if m <= 1 || m == 11 { return "winter" }
      if m <= 4 { return "spring" }
      if m <= 7 { return "summer" }
      return "fall"
    },
    "todayDate": { c in
      let f = DateFormatter()
      f.locale = Locale(identifier: "en_US")
      f.timeZone = TimeZone(identifier: "UTC")
      f.dateFormat = "MMMM d, yyyy"
      return f.string(from: c.now)
    }
  ]

  // MARK: - Metrics

  private static func humanizeMetricLabel(_ metricType: String?) -> String {
    let key = metricType ?? ""
    if let def = MetricRegistry.knownDef(for: key) { return def.label }
    return key.replacingOccurrences(of: "_", with: " ").trimmingCharacters(in: .whitespaces)
  }

  private static func nf(_ d: Double) -> String {
    d == d.rounded() ? String(Int(d)) : String(d)
  }

  /// Type-aware value formatting (batting avg `.410`, ERA `3.45`, velocity `82.3`, …), matching
  /// the metric cards. Unknown/absent types fall back to the plain whole-or-raw `nf`.
  private static func formatValue(_ v: Double, type: String?) -> String {
    if let def = MetricRegistry.knownDef(for: type ?? "") { return def.format.apply(v) }
    return nf(v)
  }

  /// Always worked out from the number: editing a stat doesn't update the saved `display_value`,
  /// and older ones were stored as "0.412". A known stat's unit comes from the registry, since an
  /// edit can save the word "unit". Mirrors web `metricDisplay`.
  private static func metricDisplay(_ m: TemplateMetricRow) -> String {
    guard let v = m.value else { return s(m.displayValue) ?? "" }
    let value = formatValue(v, type: m.metricType)
    let unit = MetricRegistry.knownDef(for: m.metricType ?? "").map(\.unit) ?? s(m.unit) ?? ""
    if ["", "count", "unit"].contains(unit) { return value }
    return unit == "%" ? "\(value)%" : "\(value) \(unit)"
  }

  /// Accepts ISO date-time or date-only ("2026-07-22").
  static func parseDate(_ iso: String) -> Date? {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    if let d = f.date(from: iso) { return d }
    let dOnly = DateFormatter()
    dOnly.locale = Locale(identifier: "en_US_POSIX")
    dOnly.timeZone = TimeZone(identifier: "UTC")
    dOnly.dateFormat = "yyyy-MM-dd"
    return dOnly.date(from: String(iso.prefix(10)))
  }

  static func monthYear(_ iso: String?) -> String? {
    guard let iso, let d = parseDate(iso) else { return nil }
    let cal = utcCalendar()
    return "\(months[cal.component(.month, from: d) - 1]) \(cal.component(.year, from: d))"
  }

  /// "Nov 14, 2026"
  static func fullDate(_ iso: String?) -> String? {
    guard let iso, let day = monthDay(iso), let date = parseDate(iso) else { return nil }
    return "\(day), \(utcCalendar().component(.year, from: date))"
  }

  /// Collapses multiple rows of the same metric_type down to the single most
  /// recent by `recorded_date`. Ties fall back to verified, then primary, then
  /// input order — so an athlete with several 60-times shows only their latest.
  private static func dedupeMostRecentPerType(_ metrics: [TemplateMetricRow]) -> [TemplateMetricRow] {
    var best: [String: (offset: Int, row: TemplateMetricRow)] = [:]
    for (idx, m) in metrics.enumerated() {
      let typeKey = m.metricType ?? ""
      guard let existing = best[typeKey] else {
        best[typeKey] = (idx, m)
        continue
      }
      let e = existing.row
      let mDate = m.recordedDate ?? "", eDate = e.recordedDate ?? ""
      let mWins: Bool
      if mDate != eDate {
        mWins = mDate > eDate
      } else if (m.verified ?? false) != (e.verified ?? false) {
        mWins = m.verified ?? false
      } else if (m.isPrimary ?? false) != (e.isPrimary ?? false) {
        mWins = m.isPrimary ?? false
      } else {
        mWins = false   // keep the earlier row (stable)
      }
      if mWins { best[typeKey] = (idx, m) }
    }
    return best.values.sorted { $0.offset < $1.offset }.map(\.row)
  }

  private static func rankMetrics(_ metrics: [TemplateMetricRow]) -> [TemplateMetricRow] {
    metrics.enumerated().sorted { lhs, rhs in
      let a = lhs.element, b = rhs.element
      if (a.isPrimary ?? false) != (b.isPrimary ?? false) { return a.isPrimary ?? false }
      if (a.verified ?? false) != (b.verified ?? false) { return a.verified ?? false }
      let ad = a.recordedDate ?? "", bd = b.recordedDate ?? ""
      if ad != bd { return ad > bd }
      return lhs.offset < rhs.offset   // stable
    }.map(\.element)
  }

  static func renderMetrics(_ metrics: [TemplateMetricRow], cap: Int = 4) -> String {
    rankMetrics(dedupeMostRecentPerType(metrics)).prefix(cap).map { m in
      let label = humanizeMetricLabel(m.metricType)
      let provenance = [m.source, monthYear(m.recordedDate)].compactMap { $0 }.joined(separator: ", ")
      let tail = provenance.isEmpty ? "" : " (\(provenance))"
      let head = label.isEmpty ? "" : "\(label): "
      return "- \(head)\(metricDisplay(m))\(tail)"
    }.joined(separator: "\n")
  }

  static func carryingTool(_ metrics: [TemplateMetricRow]) -> String? {
    guard let primary = metrics.first(where: { $0.isPrimary ?? false }) else { return nil }
    let joined = valueAndLabel(primary)
    return joined.isEmpty ? nil : joined
  }

  private static func valueAndLabel(_ m: TemplateMetricRow) -> String {
    [metricDisplay(m), humanizeMetricLabel(m.metricType)].filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// The same numbers the message lists, as short text for a subject line.
  static func metricStandouts(_ metrics: [TemplateMetricRow], cap: Int = 4) -> [SubjectStandout] {
    rankMetrics(dedupeMostRecentPerType(metrics)).prefix(cap)
      .filter { !metricDisplay($0).isEmpty }
      .map { SubjectStandout(id: "metric:\($0.metricType ?? "")", text: valueAndLabel($0)) }
  }

  static let metrics: [String: @Sendable (ResolverContext) -> String?] = [
    "metrics": { c in let b = renderMetrics(c.metrics); return b.isEmpty ? nil : b },
    "carryingTool": { c in carryingTool(c.metrics) },
    "metricsAsOf": { c in
      let dates = c.metrics.compactMap { $0.recordedDate }.filter { !$0.isEmpty }.sorted()
      guard let latest = dates.last else { return nil }
      return monthYear(latest)
    }
  ]

  // MARK: - Events

  private static func monthDay(_ iso: String?) -> String? {
    guard let iso, let d = parseDate(iso) else { return nil }
    let cal = utcCalendar()
    return "\(months[cal.component(.month, from: d) - 1]) \(cal.component(.day, from: d))"
  }

  /// An event's date as it goes into a message: "Jul 18" or "Jul 18, 2027". `today` is the athlete's.
  private static func eventDay(_ iso: String?, now: Date) -> String? {
    guard let iso, let written = monthDay(iso) else { return nil }
    return written + WrittenDay.yearSuffix(iso, today: LocalDateString.today(now: now))
  }

  private static func eventLocation(_ e: EventLite) -> String? {
    let cityState = [e.city, e.state].compactMap { s($0) }.joined(separator: ", ")
    return cityState.isEmpty ? s(e.location) : cityState
  }

  /// Upcoming (end/start today or later), soonest first, capped.
  static func selectUpcomingEvents(_ events: [EventLite], now: Date, cap: Int = 5) -> [EventLite] {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(identifier: "UTC")
    f.dateFormat = "yyyy-MM-dd"
    let today = f.string(from: now)
    return events
      .filter { e in
        let end = (e.endDate?.isEmpty == false ? e.endDate : e.startDate)
        guard let end else { return false }
        return String(end.prefix(10)) >= today
      }
      .sorted { ($0.startDate ?? "") < ($1.startDate ?? "") }
      .prefix(cap)
      .map { $0 }
  }

  static func renderEventSchedule(_ events: [EventLite], now: Date = Date(), cap: Int = 5) -> String? {
    let rows = selectUpcomingEvents(events, now: now, cap: cap).compactMap { e -> String? in
      let date = eventDay(e.startDate, now: now)
      let name = s(e.name)
      if date == nil && name == nil { return nil }
      let head = [date, name].compactMap { $0 }.joined(separator: " — ")
      let loc = eventLocation(e)
      return "- \(head)\(loc.map { ", \($0)" } ?? "")"
    }
    return rows.isEmpty ? nil : rows.joined(separator: "\n")
  }

  static func nextEvent(_ events: [EventLite], now: Date = Date()) -> (name: String?, dates: String?)? {
    guard let next = selectUpcomingEvents(events, now: now, cap: 1).first else { return nil }
    return (name: s(next.name), dates: eventDates(next, now: now))
  }

  /// "Jul 18" or "Jul 18–Jul 19". A range takes its year, if it needs one, from its last day:
  /// "Dec 30–Jan 2, 2027".
  static func eventDates(_ event: EventLite, now: Date = .now) -> String? {
    let start = monthDay(event.startDate)
    if let start, let end = monthDay(event.endDate), end != start,
       let dated = eventDay(event.endDate, now: now) {
      return "\(start)–\(dated)"
    }
    return eventDay(event.startDate, now: now)
  }

  /// Variables filled from the one event the athlete picks for this message.
  static let eventDetailKeys = ["eventName", "eventDates", "eventLocation", "rosterLink", "visitDate"]

  /// What goes stale when the athlete switches events: the event's details, and a film
  /// picked for the event before. Mirrors web `PER_EVENT_KEYS`.
  static let perEventKeys = eventDetailKeys + ["filmLink"]

  /// Values for `eventDetailKeys`. The picked event wins; what the athlete typed fills the
  /// gaps, so a detail that isn't saved is never made up. Mirrors web `eventDetailValues`.
  static func eventDetailValues(
    _ event: EventLite?, typed: [String: String] = [:], now: Date = .now
  ) -> [String: String] {
    let saved: [String: String?] = [
      "eventName": s(event?.name),
      "eventDates": event.flatMap { eventDates($0, now: now) },
      "eventLocation": event.flatMap(eventLocation),
      "rosterLink": s(event?.url),
      "visitDate": eventDay(event?.startDate, now: now)
    ]
    return eventDetailKeys.reduce(into: [:]) { values, key in
      if let value = saved[key].flatMap({ $0 }) ?? s(typed[key]) { values[key] = value }
    }
  }
}

enum CoachSalutation {
  /// "Coach Smith" for "Smith" or a last name saved as "Coach Smith"; "Coach" without a name. Same as web.
  static func text(lastName: String?) -> String {
    let name = (lastName ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: #"^coach\b\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
    return name.isEmpty ? "Coach" : "Coach \(name)"
  }
}
