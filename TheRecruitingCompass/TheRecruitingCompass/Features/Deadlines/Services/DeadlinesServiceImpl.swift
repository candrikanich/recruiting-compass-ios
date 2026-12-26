import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "DeadlinesService")

struct DeadlineInsertPayload: Encodable {
  let userId: String
  let familyUnitId: String
  let label: String
  let deadlineDate: String
  let category: String?
  let schoolId: String?

  enum CodingKeys: String, CodingKey {
    case userId = "user_id"
    case familyUnitId = "family_unit_id"
    case label
    case deadlineDate = "deadline_date"
    case category
    case schoolId = "school_id"
  }
}

struct DeadlineUpdatePayload: Encodable {
  let label: String
  let deadlineDate: String
  let category: String?
  let schoolId: String?

  enum CodingKeys: String, CodingKey {
    case label
    case deadlineDate = "deadline_date"
    case category
    case schoolId = "school_id"
  }
}

extension DeadlineUpdatePayload {
  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(label, forKey: .label)
    try container.encode(deadlineDate, forKey: .deadlineDate)
    try container.encodeIfPresent(category, forKey: .category)
    // An explicit null: leaving the key out would keep the old school when "No school" is chosen.
    try container.encode(schoolId, forKey: .schoolId)
  }

  init(_ request: DeadlineUpdateRequest) {
    self.init(
      label: request.label, deadlineDate: request.deadlineDate,
      category: request.category.serverValue, schoolId: request.schoolId)
  }
}

/// Direct-Supabase-query service for `user_deadlines`, following the
/// VideoLinks/Events pattern. RLS is family-scoped (migration
/// `20260902000000_family_shared_user_deadlines.sql`), so reads/deletes are
/// scoped by `family_unit_id`, not `user_id`.
final class DeadlinesServiceImpl: DeadlinesManaging, Sendable {
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager = .shared) {
    self.supabaseManager = supabaseManager
  }

  func fetchDeadlines(familyUnitId: String) async throws -> [Deadline] {
    logger.debug("Fetching deadlines for family unit: \(familyUnitId)")

    let deadlines: [Deadline] = try await supabaseManager.client
      .from("user_deadlines")
      .select()
      .eq("family_unit_id", value: familyUnitId)
      .order("deadline_date", ascending: true)
      .execute()
      .value

    logger.info("Fetched \(deadlines.count) deadlines")
    return deadlines
  }

  func fetchSchools(familyUnitId: String) async throws -> [School] {
    try await FamilyScopedQueries.fetchSchools(
      from: supabaseManager.client, familyUnitId: familyUnitId, orderedByName: true
    )
  }

  func createDeadline(_ request: DeadlineCreateRequest) async throws -> Deadline {
    logger.debug("Creating deadline for user: \(request.userId)")
    // INSERT needs a category (NOT NULL); omitting it on `.unknown` would fail server-side. Pickers use
    // `selectableCases`, so reaching this is a programmer error (updates may omit safely).
    assert(request.category != .unknown, "DeadlineCategory.unknown is decode-only")

    let payload = DeadlineInsertPayload(
      userId: request.userId,
      familyUnitId: request.familyUnitId,
      label: request.label,
      deadlineDate: request.deadlineDate,
      category: request.category.serverValue,
      schoolId: request.schoolId
    )

    let deadline: Deadline = try await supabaseManager.client
      .from("user_deadlines")
      .insert(payload)
      .select()
      .single()
      .execute()
      .value

    logger.info("Created deadline: \(deadline.id)")
    return deadline
  }

  func updateDeadline(id: String, familyUnitId: String, request: DeadlineUpdateRequest) async throws -> Deadline {
    logger.debug("Updating deadline: \(id)")

    let payload = DeadlineUpdatePayload(request)

    let deadline: Deadline = try await supabaseManager.client
      .from("user_deadlines")
      .update(payload)
      .eq("id", value: id)
      .eq("family_unit_id", value: familyUnitId)
      .select()
      .single()
      .execute()
      .value

    logger.info("Updated deadline: \(deadline.id)")
    return deadline
  }

  func deleteDeadline(id: String, familyUnitId: String) async throws {
    logger.debug("Deleting deadline: \(id)")

    try await supabaseManager.client
      .from("user_deadlines")
      .delete()
      .eq("id", value: id)
      .eq("family_unit_id", value: familyUnitId)
      .executeChangingRows()

    logger.info("Deleted deadline: \(id)")
  }
}
