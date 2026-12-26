import Foundation

/// What the form edits.
struct RecommendationLetterDraft: Equatable, Sendable {
  var writerName = ""
  var writerTitle = ""
  var writerEmail = ""
  var relationship = ""
  /// Reminders go out only for requested letters, so a new one starts there.
  var status = LetterStatus.requested
  var requestedDate: Date?
  var dueDate: Date?
  var receivedDate: Date?
  var notes = ""

  init() {}

  init(_ letter: RecommendationLetter) {
    writerName = letter.writerName
    writerTitle = letter.writerTitle ?? ""
    writerEmail = letter.writerEmail ?? ""
    relationship = letter.relationship ?? ""
    status = letter.status
    requestedDate = letter.requestedDate.flatMap(LetterDate.date)
    dueDate = letter.dueDate.flatMap(LetterDate.date)
    receivedDate = letter.receivedDate.flatMap(LetterDate.date)
    notes = letter.notes ?? ""
  }

  /// nil when the email is empty or fine.
  var emailError: String? {
    writerEmail.trimmed == nil ? nil : FormValidator.validateEmail(writerEmail.trimmed ?? "")
  }

  var canSave: Bool { writerName.trimmed != nil && emailError == nil }
}

/// The columns the form owns. Empty fields go out as an explicit null: a missing key would keep the old value, and
/// the database rejects empty text in a date column.
struct RecommendationLetterPayload: Encodable, Sendable {
  let draft: RecommendationLetterDraft
  /// Set only for a new letter.
  var owner: Owner?

  struct Owner: Equatable, Sendable {
    let userId: String
    let familyUnitId: String
  }

  enum CodingKeys: String, CodingKey {
    case userId = "user_id"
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

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encodeIfPresent(owner?.userId, forKey: .userId)
    try container.encodeIfPresent(owner?.familyUnitId, forKey: .familyUnitId)
    try container.encode(draft.writerName.trimmed, forKey: .writerName)
    try container.encode(draft.writerTitle.trimmed, forKey: .writerTitle)
    try container.encode(draft.writerEmail.trimmed, forKey: .writerEmail)
    try container.encode(draft.relationship.trimmed, forKey: .relationship)
    try container.encodeIfPresent(draft.status.serverValue, forKey: .status)
    try container.encode(draft.requestedDate.map(LetterDate.day), forKey: .requestedDate)
    try container.encode(draft.dueDate.map(LetterDate.day), forKey: .dueDate)
    try container.encode(draft.receivedDate.map(LetterDate.day), forKey: .receivedDate)
    try container.encode(draft.notes.trimmed, forKey: .notes)
  }
}

private extension String {
  var trimmed: String? {
    let text = trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? nil : text
  }
}
