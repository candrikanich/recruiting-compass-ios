import Foundation
import Supabase

/// Reads database state with the service-role key so a test asserts what was written, not only what the UI shows.
///
/// The key reaches the test runner as `TEST_RUNNER_E2E_SUPABASE_SERVICE_ROLE_KEY` (set by
/// `scripts/e2e/nightly-local.sh` from the throwaway stack). It is never defaulted, and the client refuses any URL
/// that is not this Mac's loopback, so a service-role key can never be sent to QA or production.
final class E2EAdminClient {
  enum SetupError: Error, CustomStringConvertible {
    case missingServiceRoleKey
    case notLocal(String)
    case missingRow(String)

    var description: String {
      switch self {
      case .missingServiceRoleKey:
        return "E2E_SUPABASE_SERVICE_ROLE_KEY is not set: run through scripts/e2e/nightly-local.sh"
      case .notLocal(let url):
        return "Refusing to use the service-role key against \(url): E2E admin access is local-stack only"
      case .missingRow(let what):
        return "Expected a database row but found none: \(what)"
      }
    }
  }

  struct SchoolRow: Decodable, Equatable {
    let name: String
    let isFavorite: Bool?

    enum CodingKeys: String, CodingKey {
      case name
      case isFavorite = "is_favorite"
    }
  }

  private struct IdRow: Decodable { let id: String }
  private struct MemberRow: Decodable {
    let familyUnitId: String
    let role: String

    enum CodingKeys: String, CodingKey {
      case familyUnitId = "family_unit_id"
      case role
    }
  }
  private struct MilestoneData: Decodable {
    let onboardingComplete: Bool?

    enum CodingKeys: String, CodingKey { case onboardingComplete = "onboarding_complete" }
  }
  private struct MilestoneRow: Decodable {
    let phaseMilestoneData: MilestoneData?

    enum CodingKeys: String, CodingKey { case phaseMilestoneData = "phase_milestone_data" }
  }

  private let client: SupabaseClient

  init() throws {
    let url = E2ETestEnvironment.supabaseURL
    guard let host = URL(string: url)?.host, ["127.0.0.1", "localhost"].contains(host) else {
      throw SetupError.notLocal(url)
    }
    let key = ProcessInfo.processInfo.environment["E2E_SUPABASE_SERVICE_ROLE_KEY"] ?? ""
    guard !key.isEmpty else { throw SetupError.missingServiceRoleKey }
    guard let supabaseURL = URL(string: url) else { throw SetupError.notLocal(url) }
    client = SupabaseClient(supabaseURL: supabaseURL, supabaseKey: key)
  }

  func userId(email: String) async throws -> String {
    let rows: [IdRow] = try await client.from("users").select("id").eq("email", value: email).execute().value
    guard let row = rows.first else { throw SetupError.missingRow("users.email = \(email)") }
    return row.id
  }

  func familyUnitId(userId: String) async throws -> String {
    let rows: [MemberRow] = try await client
      .from("family_members").select("family_unit_id, role").eq("user_id", value: userId).execute().value
    guard let row = rows.first else { throw SetupError.missingRow("family_members.user_id = \(userId)") }
    return row.familyUnitId
  }

  func memberships(userId: String) async throws -> [(familyUnitId: String, role: String)] {
    let rows: [MemberRow] = try await client
      .from("family_members").select("family_unit_id, role").eq("user_id", value: userId).execute().value
    return rows.map { ($0.familyUnitId, $0.role) }
  }

  func schools(familyUnitId: String) async throws -> [SchoolRow] {
    try await client
      .from("schools").select("name, is_favorite").eq("family_unit_id", value: familyUnitId).execute().value
  }

  func guardianClaimEmails(playerUserId: String) async throws -> [String] {
    struct ClaimRow: Decodable {
      let guardianEmail: String

      enum CodingKeys: String, CodingKey { case guardianEmail = "guardian_email" }
    }
    let rows: [ClaimRow] = try await client
      .from("guardian_claims").select("guardian_email").eq("player_user_id", value: playerUserId).execute().value
    return rows.map(\.guardianEmail)
  }

  private struct NotificationInsert: Encodable {
    let userId: String
    let type: String
    let title: String
    let message: String
    let relatedEntityType: String
    let relatedEntityId: String
    let actionUrl: String

    enum CodingKeys: String, CodingKey {
      case userId = "user_id"
      case type, title, message
      case relatedEntityType = "related_entity_type"
      case relatedEntityId = "related_entity_id"
      case actionUrl = "action_url"
    }
  }

  /// Seeds the row web#2274 writes when a coach uses the public profile contact form.
  func insertProfileContactNotification(userId: String, title: String) async throws {
    let row = NotificationInsert(
      userId: userId,
      type: "inbound_interaction",
      title: title,
      message: "A coach used your profile contact form.",
      relatedEntityType: "profile_contact",
      relatedEntityId: UUID().uuidString,
      actionUrl: "/settings/player-details?tab=inbox"
    )
    try await client.from("notifications").insert(row).execute()
  }

  private struct ProfileContactInsert: Encodable {
    let familyUnitId: String
    let type = "contact"
    let coachName: String
    let schoolName: String
    let program: String
    let note: String

    enum CodingKeys: String, CodingKey {
      case familyUnitId = "family_unit_id"
      case type
      case coachName = "coach_name"
      case schoolName = "school_name"
      case program, note
    }
  }

  /// Seeds a pending lead in the family's Inbox, as the public profile contact form does (service role only).
  func insertProfileContact(familyUnitId: String, coachName: String) async throws {
    let row = ProfileContactInsert(
      familyUnitId: familyUnitId, coachName: coachName, schoolName: "State University", program: "Soccer",
      note: "Saw your film and would like to talk.")
    try await client.from("profile_contacts").insert(row).execute()
  }

  func onboardingComplete(userId: String) async throws -> Bool {
    let rows: [MilestoneRow] = try await client
      .from("users").select("phase_milestone_data").eq("id", value: userId).execute().value
    return rows.first?.phaseMilestoneData?.onboardingComplete ?? false
  }

  private struct SchoolWithCoordinateInsert: Encodable {
    let id: String
    let userId: String
    let familyUnitId: String
    let name: String
    let location: String
    let status = "interested"
    let isFavorite = false
    let pros: [String] = []
    let cons: [String] = []
    let academicInfo: [String: Double]

    enum CodingKeys: String, CodingKey {
      case id, name, location, status, pros, cons
      case userId = "user_id"
      case familyUnitId = "family_unit_id"
      case isFavorite = "is_favorite"
      case academicInfo = "academic_info"
    }
  }

  /// Seeds a school with map coordinates in an existing family; returns its id for cleanup.
  func insertSchoolWithCoordinate(
    userId: String, familyUnitId: String, name: String, location: String, latitude: Double, longitude: Double
  ) async throws -> String {
    let id = UUID().uuidString
    let row = SchoolWithCoordinateInsert(
      id: id, userId: userId, familyUnitId: familyUnitId, name: name, location: location,
      academicInfo: ["latitude": latitude, "longitude": longitude])
    try await client.from("schools").insert(row).execute()
    return id
  }

  func deleteSchool(id: String) async throws {
    try await client.from("schools").delete().eq("id", value: id).execute()
  }
}
