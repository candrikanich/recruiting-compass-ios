import Foundation

/// Counts behind "Since you were away", from `POST /api/dashboard/visit`. Web owns the 3-day gap, the queries and
/// when the summary ends, so both apps always say the same thing.
struct AwaySummary: Decodable, Equatable, Sendable {
  /// When the viewer last opened their dashboard, ISO 8601.
  let awaySince: String
  let coachEmails: Int
  let familyInteractions: Int
  /// The rest are due in the next 14 days.
  let events: Int
  let deadlines: Int
  let offerDeadlines: Int

  struct Line: Equatable, Identifiable {
    enum Kind: String {
      case coachEmails, familyInteractions, events, deadlines, offers
    }
    let kind: Kind
    let text: String
    var id: Kind { kind }

    var destination: MoreMenuSection {
      switch kind {
      case .coachEmails: .inboundDrafts
      // Activity, not Interactions: a player's Interactions list only holds the ones they logged themselves.
      case .familyInteractions: .activity
      case .events, .deadlines: .calendar
      case .offers: .offers
      }
    }

    /// Calendar opens showing only what was counted.
    var calendarFilter: CalendarFilter? {
      switch kind {
      case .events: .events
      case .deadlines: .deadlines
      default: nil
      }
    }
  }

  /// What happened while they were away. A count of zero has no line.
  var happened: [Line] {
    [
      Self.line(coachEmails, .coachEmails, one: "1 new forwarded email to review", many: "\(coachEmails) new forwarded emails to review"),
      Self.line(
        familyInteractions, .familyInteractions,
        one: "1 interaction logged by your family", many: "\(familyInteractions) interactions logged by your family")
    ].compactMap(\.self)
  }

  var comingUp: [Line] {
    [
      Self.line(events, .events, one: "1 event", many: "\(events) events"),
      Self.line(deadlines, .deadlines, one: "1 deadline", many: "\(deadlines) deadlines"),
      Self.line(offerDeadlines, .offers, one: "1 offer to answer", many: "\(offerDeadlines) offers to answer")
    ].compactMap(\.self)
  }

  private static func line(
    _ count: Int, _ kind: Line.Kind, one: String.LocalizationValue, many: String.LocalizationValue
  ) -> Line? {
    guard count > 0 else { return nil }
    return Line(kind: kind, text: String(localized: count == 1 ? one : many))
  }

  /// "Dec 2", or nil when the date can't be read (the heading then leaves it out).
  var lastHere: String? {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let date = fractional.date(from: awaySince) ?? ISO8601DateFormatter().date(from: awaySince)
    return date?.formatted(.dateTime.month(.abbreviated).day())
  }
}
