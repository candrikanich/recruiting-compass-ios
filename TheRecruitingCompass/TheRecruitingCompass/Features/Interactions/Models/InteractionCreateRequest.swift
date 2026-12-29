import Foundation

/// Request model for creating a new interaction
struct InteractionCreateRequest: Codable, RetryableCreate {
  var id: String?
  let schoolId: String?
  let coachId: String?
  let eventId: String?
  let type: String?
  let direction: String?
  let occurredAt: String
  let subject: String?
  let content: String?
  let sentiment: String?
  let loggedBy: String
  let familyUnitId: String

  static let ownerColumns: Set = ["logged_by", "family_unit_id"]
  static let columns = CodingKeys.allCases.map(\.rawValue)
  var retryMatch: [String: String] { ["logged_by": loggedBy, "family_unit_id": familyUnitId] }

  enum CodingKeys: String, CodingKey, CaseIterable {
    case id
    case schoolId = "school_id"
    case coachId = "coach_id"
    case eventId = "event_id"
    case type
    case direction
    case occurredAt = "occurred_at"
    case subject
    case content
    case sentiment
    case loggedBy = "logged_by"
    case familyUnitId = "family_unit_id"
  }

  private static let isoFormatter: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
  }()

  /// Create a request from form state. Throws `FamilyUnitID.MissingError` rather than send a blank family id.
  init(
    schoolId: String?,
    coachId: String?,
    eventId: String? = nil,
    type: InteractionType,
    direction: Direction,
    occurredAt: Date,
    subject: String?,
    content: String?,
    sentiment: Sentiment?,
    loggedBy: String,
    familyUnitId: String?
  ) throws {
    self.schoolId = schoolId
    self.coachId = coachId
    self.eventId = eventId
    assert(type != .unknown, "InteractionType.unknown is decode-only")
    self.type = type.serverValue
    assert(direction != .unknown, "Direction.unknown is decode-only")
    self.direction = direction.serverValue
    self.sentiment = sentiment?.serverValue

    // Convert date to UTC ISO8601 string
    self.occurredAt = Self.isoFormatter.string(from: occurredAt)

    // Sanitize text fields (HTML/XSS prevention): trim, strip HTML, then nil if empty
    let trimmedSubject = subject?.trimmingCharacters(in: .whitespacesAndNewlines)
    self.subject = trimmedSubject.flatMap { DataSanitizer.nilIfEmpty(DataSanitizer.stripHtmlTags($0)) }
    let trimmedContent = content?.trimmingCharacters(in: .whitespacesAndNewlines)
    self.content = trimmedContent.flatMap { DataSanitizer.nilIfEmpty(DataSanitizer.stripHtmlTags($0)) }

    self.loggedBy = loggedBy
    self.familyUnitId = try FamilyUnitID.require(familyUnitId)
  }
}
