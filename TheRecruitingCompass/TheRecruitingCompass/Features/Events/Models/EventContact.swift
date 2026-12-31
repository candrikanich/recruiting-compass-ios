import Foundation

extension InteractionType {
  /// A message about an event is saved with it too, but isn't meeting the coach. A type this version doesn't
  /// know never counts as one.
  var isMeeting: Bool {
    switch self {
    case .email, .text, .directMessage, .tweet, .unknown: false
    default: true
    }
  }
}

/// Something the family logged with a coach about one event.
struct EventContact: Decodable, Equatable, Sendable {
  let coachId: String?
  let type: InteractionType

  enum CodingKeys: String, CodingKey {
    case type
    case coachId = "coach_id"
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
