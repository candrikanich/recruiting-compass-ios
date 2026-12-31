import Foundation

extension InteractionType {
  /// A message about an event is saved with it too, but isn't meeting the coach. A type this version doesn't
  /// know never counts as one.
  var isMeeting: Bool { !isWritten && self != .unknown }

  var isWritten: Bool { [.email, .text, .directMessage, .tweet].contains(self) }
}

/// Something the family logged with a coach about one event.
struct EventContact: Decodable, Equatable, Sendable {
  let coachId: String?
  let type: InteractionType
  var direction: String?
  var occurredAt: String?

  enum CodingKeys: String, CodingKey {
    case type, direction
    case coachId = "coach_id"
    case occurredAt = "occurred_at"
  }

  private var date: Date? {
    guard let occurredAt else { return nil }
    return Interaction.iso8601Formatter.date(from: occurredAt) ?? Interaction.iso8601FallbackFormatter.date(from: occurredAt)
  }

  /// When the athlete last wrote to each coach about an event, once it had begun. Anything earlier was an
  /// introduction. Mirrors web `followUpsSent`.
  static func followUpsSent(_ contacts: [EventContact], eventStart: String) -> [String: Date] {
    guard let start = DateFormatting.parseDateOnly(String(eventStart.prefix(10))) else { return [:] }
    let sent = contacts.compactMap { contact -> (String, Date)? in
      guard let coachId = contact.coachId, let date = contact.date, date >= start,
            contact.type.isWritten, contact.direction == Direction.outbound.rawValue else { return nil }
      return (coachId, date)
    }
    return Dictionary(sent, uniquingKeysWith: max)
  }
}

/// A row of an event's school list. `schoolId` is nil for a name that was typed in and isn't saved.
struct ListedSchool: Decodable, Equatable, Sendable {
  let schoolId: String?

  enum CodingKeys: String, CodingKey { case schoolId = "school_id" }
}

/// One school's coaches who can still be added to an event.
struct SchoolCoaches: Identifiable, Equatable {
  let id: String
  let name: String
  let coaches: [Coach]
}
