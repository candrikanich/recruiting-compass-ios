import Foundation

/// What the athlete said about a step. A step with no saved status is still open.
enum EventStepStatus: String, Codable, Sendable {
  case completed, skipped
  /// Added on the server after this version shipped.
  case unknown

  init(from decoder: Decoder) throws {
    self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
  }
}

/// A saved `event_step_progress` row.
struct EventStepRecord: Decodable, Equatable, Sendable {
  let stepKey: String
  let status: EventStepStatus
  /// The date it was due when it was recorded, "YYYY-MM-DD". Moving the event doesn't change it.
  let dueOn: String

  enum CodingKeys: String, CodingKey {
    case status
    case stepKey = "step_key"
    case dueOn = "due_on"
  }
}

/// One dated step for a camp or showcase. Dates are "YYYY-MM-DD".
struct EventStep: Identifiable, Equatable, Sendable {
  let key: String
  let title: String
  let items: [String]
  /// Nil while the step is open.
  let status: EventStepStatus?
  let dueOn: String
  /// Last day to send what this step drafts. Open steps only.
  let sendBy: String?
  let isOverdue: Bool
  /// Preparation can't be reopened once the event starts: it would vanish.
  let canUndo: Bool

  var id: String { key }
  var isOpen: Bool { status == nil }
}

/// The dated steps for a camp or showcase, ported from web `domain/events/steps.ts`. The steps are in
/// `event-steps.json` and both apps run `event-step-cases.json`; web owns both files (as
/// `content/event-steps/steps.json`), so change them there and copy them here.
enum EventSteps {
  struct EventDates {
    let type: String
    let startDate: String
    let endDate: String?
    /// The local day the family added the event, when known.
    let addedOn: String?
  }

  struct Content: Decodable {
    let eventTypes: [String]
    let steps: [Definition]
  }

  struct Definition: Decodable {
    /// `before` counts back from the first day, `after` on from the last.
    enum Phase: String, Decodable { case before, after }

    let key: String
    let phase: Phase
    let dueDays: Int
    let sendByDays: Int?
    let title: String
    let items: [String]
  }

  /// Nil only if the bundled file is broken, which `EventStepsTests` would catch.
  static let content: Content? = {
    guard let url = Bundle.main.url(forResource: "event-steps", withExtension: "json")
      ?? Bundle.main.url(forResource: "event-steps", withExtension: "json", subdirectory: "Resources"),
      let data = try? Data(contentsOf: url)
    else { return nil }
    return try? JSONDecoder().decode(Content.self, from: data)
  }()

  static func exist(forEventType type: String) -> Bool {
    content?.eventTypes.contains(type) ?? false
  }

  /// Open steps are calculated from the event's current dates, so moving the event moves them. A recorded step
  /// keeps the due date saved with it. Nothing is due before the day the event was added, and preparation left
  /// open drops off once the event starts.
  static func build(for event: EventDates, progress: [EventStepRecord], today: String) -> [EventStep] {
    guard let content, content.eventTypes.contains(event.type) else { return [] }
    // Dates in this form sort in calendar order, so they compare as text.
    let lastDay = max(event.startDate, event.endDate ?? event.startDate)

    return content.steps.compactMap { step in
      let isOver = step.phase == .before && today >= event.startDate
      if let saved = progress.first(where: { $0.stepKey == step.key }) {
        return EventStep(
          key: step.key, title: step.title, items: step.items, status: saved.status, dueOn: saved.dueOn,
          sendBy: nil, isOverdue: false, canUndo: !isOver)
      }
      guard !isOver else { return nil }

      func notBeforeAdded(_ date: String) -> String { max(date, event.addedOn ?? date) }
      let due = step.phase == .before
        ? addDays(-step.dueDays, to: event.startDate) : addDays(step.dueDays, to: lastDay)
      guard let dueOn = due.map(notBeforeAdded) else { return nil }
      return EventStep(
        key: step.key, title: step.title, items: step.items, status: nil, dueOn: dueOn,
        sendBy: step.sendByDays.flatMap { addDays(-$0, to: event.startDate) }.map(notBeforeAdded),
        isOverdue: dueOn < today, canUndo: false)
    }
  }

  /// Counts in GMT, where every day is 24 hours, so a clock change can't move a date.
  private static func addDays(_ days: Int, to date: String) -> String? {
    let style = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
    guard let day = try? style.parse(date) else { return nil }
    return style.format(day.addingTimeInterval(TimeInterval(days) * 86_400))
  }
}

extension FullEvent {
  func steps(progress: [EventStepRecord], today: String) -> [EventStep] {
    EventSteps.build(
      for: .init(
        type: type, startDate: String(startDate.prefix(10)), endDate: endDate.map { String($0.prefix(10)) },
        addedOn: Self.localDay(createdAt)),
      progress: progress, today: today)
  }

  /// Postgres sends microseconds, which the fractional ISO formatter handles only sometimes, so they come off first.
  private static func localDay(_ timestamp: String) -> String? {
    DashboardSummary.parseTimestamp(timestamp.replacing(/\.\d+/, with: "")).map(DateFormatting.dateOnlyString(from:))
  }
}
