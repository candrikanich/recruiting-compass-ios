import Foundation

/// One thing worth having in place before a first message to a coach. Advice only: nothing here
/// blocks a send. `PreSendCheck` looks at the message itself.
///
/// Web uses the same rules (`domain/outreach/readiness.ts`), and both run the cases in
/// `outreach-readiness-cases.json`, so change the rules on both or neither.
struct ReadinessItem: Identifiable, Equatable, Sendable {
  enum Key: String, CaseIterable, Sendable {
    case basics, metric, video, academics, programNote

    /// The others apply to every athlete and every program.
    var isSkippable: Bool { [.metric, .video, .academics].contains(self) }
  }

  enum State: String, Sendable {
    case done, open, notApplicable
  }

  /// Where an item gets fixed.
  enum Fix: Equatable, Sendable {
    case profile(ProfilePage), metrics
  }

  let key: Key
  let state: State
  let title: String
  /// What is missing. Empty unless the item is open.
  let detail: String
  /// Nil for the reason, which is written on the message form, and for a name the viewer can't edit.
  let fix: Fix?

  var id: Key { key }

  fileprivate init(_ key: Key, title: String, gap: String, fix: Fix?, notApplicable: [String] = []) {
    self.key = key
    self.title = title
    self.fix = fix
    let isSkipped = key.isSkippable && notApplicable.contains(key.rawValue)
    state = gap.isEmpty ? .done : isSkipped ? .notApplicable : .open
    detail = state == .open ? gap : ""
  }
}

enum OutreachReadiness {
  struct Metric: Equatable, Sendable {
    let source: String?
    let recordedDate: String?
  }

  struct Input {
    var name = ""
    /// A name belongs to the athlete's own account, so a parent has no page to change it on.
    var canEditName = true
    var gradYear: Int?
    var sport = ""
    var position = ""
    /// False when the sport has no positions or events to choose from.
    var positionApplies = true
    var metrics: [Metric] = []
    /// Nil when they couldn't be loaded, so they aren't called missing.
    var films: [VideoLinkHealth]?
    var hasAcademics = false
    /// The reason for writing to this one program.
    var programNote = ""
    /// Keys the family marked as not fitting this athlete.
    var notApplicable: [String] = []
  }

  /// Message details this check already asks for, so the form's own list of profile gaps leaves
  /// them out. Academics stay there: one score is enough here, but the message can use both.
  static let coveredDetails: Set<String> = ["playerName", "gradYear", "position", "metrics", "videoLink"]

  static func items(_ input: Input) -> [ReadinessItem] {
    let basics = missingBasics(input)
    let labels = basics.map(\.label).joined(separator: ", ")
    let basicsPage = basics.first { $0.page != .name || input.canEditName }?.page
    return [
      ReadinessItem(
        .basics, title: String(localized: "Profile basics"),
        gap: basics.isEmpty ? "" : String(localized: "Still needed: \(labels)."),
        fix: basics.isEmpty ? .profile(.basics) : basicsPage.map(ReadinessItem.Fix.profile)),
      metric(input.metrics, notApplicable: input.notApplicable)
    ] + (input.films.map { [video($0, notApplicable: input.notApplicable)] } ?? []) + [
      ReadinessItem(
        .academics, title: String(localized: "Academics"),
        gap: input.hasAcademics ? "" : String(localized: "Add your GPA or a test score."),
        fix: .profile(.academics), notApplicable: input.notApplicable),
      ReadinessItem(
        .programNote, title: String(localized: "Why this program"), gap: noteGap(input.programNote), fix: nil)
    ]
  }

  static func metric(_ metrics: [Metric], notApplicable: [String]) -> ReadinessItem {
    let isReady = metrics.contains { $0.source.nonBlankTrimmed != nil && $0.recordedDate.nonBlankTrimmed != nil }
    let gap = metrics.isEmpty
      ? String(localized: "Add one number, with where it came from and when.")
      : String(localized: "Your metrics need a source and a date. \"Self-reported\" is fine.")
    return ReadinessItem(
      .metric, title: String(localized: "A metric with its source and date"),
      gap: isReady ? "" : gap, fix: .metrics, notApplicable: notApplicable)
  }

  static func video(_ films: [VideoLinkHealth], notApplicable: [String]) -> ReadinessItem {
    let gap = films.isEmpty
      ? String(localized: "Add a link the coach can open.")
      : String(localized: "Your saved video link isn't working. Add one that opens.")
    return ReadinessItem(
      .video, title: String(localized: "Video link"),
      gap: films.contains { $0 != .broken } ? "" : gap, fix: .profile(.athletics), notApplicable: notApplicable)
  }

  private static func missingBasics(_ input: Input) -> [(label: String, page: ProfilePage)] {
    func isBlank(_ text: String) -> Bool { Optional(text).nonBlankTrimmed == nil }
    var missing: [(label: String, page: ProfilePage)] = []
    if isBlank(input.name) { missing.append((String(localized: "Name"), .name)) }
    if isBlank(input.sport) { missing.append((String(localized: "Sport"), .basics)) }
    if input.gradYear == nil { missing.append((String(localized: "Grad year"), .basics)) }
    if isBlank(input.position), input.positionApplies {
      missing.append((String(localized: "Position / event"), .athletics))
    }
    return missing
  }

  private static func noteGap(_ note: String) -> String {
    guard let text = Optional(note).nonBlankTrimmed else {
      return String(localized: "Say why this program, in a sentence that wouldn't fit any other.")
    }
    return text == QuickCommunicationViewModel.MissingInfoField.programNoteStarter
      ? String(localized: "That's still the starter sentence. Make it about this program.") : ""
  }
}
