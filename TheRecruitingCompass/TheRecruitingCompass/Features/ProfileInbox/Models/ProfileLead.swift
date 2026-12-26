import Foundation

/// One inbound lead from the public profile's Contact or Express-interest form
/// (`GET /api/player/profile/contacts`, web `useProfileContacts.ts`).
struct ProfileLead: Decodable, Identifiable, Equatable, Sendable {
  enum LeadType: String, Decodable, Sendable { case contact, interest }
  enum Status: String, Decodable, Sendable { case pending, resolved, dismissed }

  let id: String
  let type: LeadType
  let coachName: String
  let coachEmail: String?
  let coachTitle: String?
  let schoolName: String?
  let program: String?
  let note: String?
  let matchedCoachId: String?
  let status: Status
  let interactionId: String?
  let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id, type, program, note, status
    case coachName = "coach_name"
    case coachEmail = "coach_email"
    case coachTitle = "coach_title"
    case schoolName = "school_name"
    case matchedCoachId = "matched_coach_id"
    case interactionId = "interaction_id"
    case createdAt = "created_at"
  }

  /// "Program · School", skipping whichever is missing; nil when both are.
  var programAndSchool: String? {
    let parts = [program, schoolName].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }
}

struct ProfileContactCounts: Decodable, Equatable, Sendable {
  let interestThisMonth: Int
  let contactThisMonth: Int
  let totalThisMonth: Int

  static let zero = ProfileContactCounts(interestThisMonth: 0, contactThisMonth: 0, totalThisMonth: 0)
}

struct ProfileInbox: Decodable, Equatable, Sendable {
  let leads: [ProfileLead]
  let counts: ProfileContactCounts
}
