import Foundation

/// The athlete's one-page resume, built from what is already saved. A section with nothing in it is
/// left out, never shown as a blank to fill in.
///
/// Web uses the same rules (`domain/resume/resume.ts`). Both run resume-cases.json, so change the
/// rules on both or neither.
struct Resume: Equatable, Sendable {
  struct Row: Equatable, Sendable {
    let text: String
    var detail: String?
    var url: URL?
  }

  struct Section: Equatable, Sendable, Identifiable {
    enum Key: String, Sendable {
      case contact, metrics, academics, video, awards, extracurriculars, service
    }

    let key: Key
    let title: String
    var rows: [Row]
    var id: Key { key }
  }

  enum ContactKey: String, CaseIterable, Sendable {
    case email, phone, hometown, instagram, twitter
  }

  struct ContactOption: Equatable, Sendable, Identifiable {
    let key: ContactKey
    /// As it would be printed.
    let text: String
    var id: ContactKey { key }
  }

  struct Film: Equatable, Sendable {
    let url: String
    let title: String?
    let health: VideoLinkHealth
  }

  struct Input: Sendable {
    var name = ""
    var gradYear: Int?
    var sport = ""
    var positions: [String] = []
    var school = ""
    var clubTeam = ""
    var metrics: [TemplateMetricRow] = []
    var gpa: Double?
    var satScore: Int?
    var actScore: Int?
    var intendedMajor = ""
    var films: [Film] = []
    var awards: [ProfileAward] = []
    var activities: [ProfileActivity] = []
    /// What is saved. Nothing here is printed unless it's also chosen.
    var contact: [ContactKey: String] = [:]
  }

  static let maxMetrics = 4
  /// Keeps the page to one sheet. The screen says when something didn't fit.
  static let maxRows = 8

  let name: String
  /// "Class of 2028 · Baseball · Shortstop, Third Base"
  let headline: String
  /// "Mesa Ridge High School · Desert Hawks"
  let teams: String
  let sections: [Section]
  /// Kinds of metric left off because none of their readings say where they came from.
  let unsourcedMetrics: [String]
  /// Sections with more than fits on the page.
  let shortened: [String]

  var isEmpty: Bool { name.isEmpty && headline.isEmpty && teams.isEmpty && sections.isEmpty }

  /// - Parameter chosen: contact details the athlete picked for this copy.
  init(_ input: Input, chosen: Set<ContactKey>) {
    let metrics = Self.metricRows(input.metrics)
    let all = [
      Section(
        key: .contact, title: String(localized: "Contact"),
        rows: Self.contactOptions(input.contact).filter { chosen.contains($0.key) }.map { Row(text: $0.text) }),
      Section(key: .metrics, title: String(localized: "Key metrics"), rows: metrics.rows),
      Section(key: .academics, title: String(localized: "Academics"), rows: Self.academicRows(input)),
      Section(key: .video, title: String(localized: "Video"), rows: Self.videoRows(input.films)),
      Section(
        key: .awards, title: String(localized: "Awards"),
        rows: input.awards.compactMap { award in
          let title = award.title.trimmed
          return title.isEmpty ? nil : Row(text: title, detail: award.year.map(String.init))
        }),
      Section(
        key: .extracurriculars, title: String(localized: "Activities"),
        rows: Self.activityRows(input.activities, .extracurricular)),
      Section(
        key: .service, title: String(localized: "Community service"),
        rows: Self.activityRows(input.activities, .service))
    ]
    name = input.name.trimmed
    headline = Self.joined(
      [input.gradYear.map { "Class of \(String($0))" } ?? "", input.sport, Self.joined(input.positions, ", ")], " · ")
    teams = Self.joined([input.school, input.clubTeam], " · ")
    sections = all.filter { !$0.rows.isEmpty }.map {
      Section(key: $0.key, title: $0.title, rows: Array($0.rows.prefix(Self.maxRows)))
    }
    unsourcedMetrics = metrics.unsourced
    shortened = all.filter { $0.rows.count > Self.maxRows }.map(\.title)
  }

  /// The contact details there are to choose from.
  static func contactOptions(_ contact: [ContactKey: String]) -> [ContactOption] {
    ContactKey.allCases.compactMap { key in
      let value = (contact[key] ?? "").trimmed
      guard !value.isEmpty else { return nil }
      let handle = value.hasPrefix("@") ? String(value.dropFirst()) : value
      switch key {
      case .email, .hometown: return .init(key: key, text: value)
      case .phone: return .init(key: key, text: TemplateComputed.usPhone(value) ?? value)
      case .instagram: return .init(key: key, text: "Instagram: @\(handle)")
      case .twitter: return .init(key: key, text: "X: @\(handle)")
      }
    }
  }

  private static func joined(_ parts: [String], _ separator: String) -> String {
    parts.map(\.trimmed).filter { !$0.isEmpty }.joined(separator: separator)
  }

  private static func academicRows(_ input: Input) -> [Row] {
    [
      input.gpa.flatMap { $0 > 0 ? "GPA: \(String(format: "%g", $0))" : nil },
      input.satScore.flatMap { $0 > 0 ? "SAT: \(String($0))" : nil },
      input.actScore.flatMap { $0 > 0 ? "ACT: \(String($0))" : nil },
      input.intendedMajor.trimmed.isEmpty ? nil : String(localized: "Intended major: \(input.intendedMajor.trimmed)")
    ].compactMap { $0 }.map { Row(text: $0) }
  }

  private static func videoRows(_ films: [Film]) -> [Row] {
    for film in films where film.health != .broken {
      guard let url = URL(string: film.url.trimmed), ["http", "https"].contains(url.scheme?.lowercased()),
            url.host?.isEmpty == false else { continue }
      let title = (film.title ?? "").trimmed
      return [Row(text: title.isEmpty ? String(localized: "Highlights") : title, detail: film.url.trimmed, url: url)]
    }
    return []
  }

  private static func activityRows(_ activities: [ProfileActivity], _ kind: ProfileActivity.Kind) -> [Row] {
    ProfileActivity.cleaned(activities).filter { $0.kind == kind }
      .map { Row(text: $0.title, detail: $0.detail.isEmpty ? nil : $0.detail) }
  }

  private static func metricText(_ metric: TemplateMetricRow) -> String {
    let def = MetricRegistry.def(for: metric.metricType ?? "")
    // The saved unit and display text can be stale, so both come from the registry.
    let value = metric.value.map(def.format.apply) ?? (metric.displayValue ?? "").trimmed
    return value.isEmpty ? "" : "\(def.label): \(joined([value, def.unit], " "))"
  }

  private static func metricRows(_ metrics: [TemplateMetricRow]) -> (rows: [Row], unsourced: [String]) {
    let usable = metrics.filter { $0.metricType != nil && !metricText($0).isEmpty }
    var newestByType: [String: (metric: TemplateMetricRow, detail: String)] = [:]
    for metric in usable {
      guard let type = metric.metricType, let source = MetricSource.normalized(metric.source),
            let recorded = metric.recordedDate, let date = TemplateComputed.fullDate(recorded) else { continue }
      if let known = newestByType[type]?.metric.recordedDate, known >= recorded { continue }
      newestByType[type] = (metric, "\(source), \(date)")
    }
    let headline = Set(usable.filter { $0.isPrimary ?? false }.compactMap(\.metricType))
    let rows = newestByType.sorted { lhs, rhs in
      let isLeft = headline.contains(lhs.key), isRight = headline.contains(rhs.key)
      if isLeft != isRight { return isLeft }
      let left = lhs.value.metric.recordedDate ?? "", right = rhs.value.metric.recordedDate ?? ""
      return left == right ? lhs.key < rhs.key : left > right
    }.prefix(maxMetrics).map { Row(text: metricText($0.value.metric), detail: $0.value.detail) }

    var unsourced: [String] = []
    for type in usable.compactMap(\.metricType) where newestByType[type] == nil {
      let label = MetricRegistry.def(for: type).label
      if !unsourced.contains(label) { unsourced.append(label) }
    }
    return (rows, unsourced)
  }
}

private extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
