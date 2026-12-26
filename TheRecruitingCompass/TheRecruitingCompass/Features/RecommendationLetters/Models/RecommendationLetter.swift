import Foundation

/// A letter someone is asked to write for the athlete. The access rules are per family, so every member sees and
/// manages the same letters.
struct RecommendationLetter: Decodable, Identifiable, Sendable, Equatable {
  let id: String
  let familyUnitId: String?
  let writerName: String
  let writerTitle: String?
  let writerEmail: String?
  let relationship: String?
  let status: LetterStatus
  let requestedDate: String?   // "YYYY-MM-DD" (DATE columns)
  let dueDate: String?
  let receivedDate: String?
  let notes: String?

  enum CodingKeys: String, CodingKey {
    case id
    case familyUnitId = "family_unit_id"
    case writerName = "writer_name"
    case writerTitle = "writer_title"
    case writerEmail = "writer_email"
    case relationship
    case status
    case requestedDate = "requested_date"
    case dueDate = "due_date"
    case receivedDate = "received_date"
    case notes
  }
}

extension RecommendationLetter {
  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      id: try container.decode(String.self, forKey: .id),
      familyUnitId: try container.decodeIfPresent(String.self, forKey: .familyUnitId),
      writerName: try container.decode(String.self, forKey: .writerName),
      writerTitle: try container.decodeIfPresent(String.self, forKey: .writerTitle),
      writerEmail: try container.decodeIfPresent(String.self, forKey: .writerEmail),
      relationship: try container.decodeIfPresent(String.self, forKey: .relationship),
      // The column has a default but allows null.
      status: try container.decodeIfPresent(LetterStatus.self, forKey: .status) ?? .notRequested,
      requestedDate: try container.decodeIfPresent(String.self, forKey: .requestedDate),
      dueDate: try container.decodeIfPresent(String.self, forKey: .dueDate),
      receivedDate: try container.decodeIfPresent(String.self, forKey: .receivedDate),
      notes: try container.decodeIfPresent(String.self, forKey: .notes)
    )
  }

  /// Only a letter still awaited can be late, whatever its due date.
  func deadline(now: Date = .now, calendar: Calendar = .current) -> LetterDeadline {
    guard status.isAwaited, let dueDate, let due = LetterDate.date(from: dueDate),
          let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day
    else { return .ok }
    if days < 0 { return .overdue }
    return days <= 7 ? .dueSoon : .ok
  }

  /// Newest request first, with letters not requested yet at the top, as on web.
  static func newestFirst(_ lhs: RecommendationLetter, _ rhs: RecommendationLetter) -> Bool {
    let (left, right) = (lhs.requestedDate ?? "9999", rhs.requestedDate ?? "9999")
    return left == right ? (lhs.writerName, lhs.id) < (rhs.writerName, rhs.id) : left > right
  }
}
