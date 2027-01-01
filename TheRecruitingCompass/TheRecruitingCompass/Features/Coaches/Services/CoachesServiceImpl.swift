import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "CoachesService")

/// Sendable: Stateless service with no mutable properties
final class CoachesServiceImpl: CoachesManaging, Sendable {
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager) {
    self.supabaseManager = supabaseManager
  }

  func fetchSchools(familyUnitId: String) async throws -> [School] {
    try await logger.fetch("schools") {
      try await FamilyScopedQueries.fetchSchools(from: supabaseManager.client, familyUnitId: familyUnitId)
    }
  }

  func fetchCoaches(schoolIds: [String]) async throws -> [Coach] {
    guard !schoolIds.isEmpty else {
      logger.debug("No school IDs provided, returning empty coaches list")
      return []
    }

    return try await logger.fetch("coaches") {
      try await supabaseManager.client
        .from("coaches")
        .select()
        .in("school_id", values: schoolIds)
        .order("last_name")
        .execute()
        .value
    }
  }

  func fetchCoach(id: String) async throws -> Coach {
    logger.debug("Fetching coach: \(id)")
    let coach: Coach = try await supabaseManager.client
      .from("coaches")
      .select()
      .eq("id", value: id)
      .single()
      .execute()
      .value
    logger.info("Fetched coach: \(coach.fullName)")
    return coach
  }

  func createCoach(request: CoachCreateRequest) async throws -> Coach {
    let actor = await RetentionAnalytics.shared.actorId
    logger.debug("Creating coach: \(request.firstName) \(request.lastName)")

    let result: Coach = try await supabaseManager.client.insertOrRetry(request, into: "coaches")

    logger.info("Coach created: \(result.id)")
    RecordAnalytics.coachAdded()
    await RetentionAnalytics.shared.recordAction(.coach, by: actor)
    return result
  }

  func deleteCoach(id: String) async throws {
    logger.debug("Deleting coach: \(id)")
    try await supabaseManager.client
      .from("coaches")
      .delete()
      .eq("id", value: id)
      .executeChangingRows()
    logger.info("Coach deleted: \(id)")
  }

  func cascadeDeleteCoach(id: String) async throws -> DeleteResult {
    logger.debug("Cascade deleting coach: \(id)")
    let result: DeleteResult = try await supabaseManager.client
      .rpc("cascade_delete_coach", params: ["coach_id": id])
      .execute()
      .value
    logger.info("Cascade delete complete for coach: \(id)")
    return result
  }

  func updateCoach(id: String, updates: CoachUpdateRequest) async throws -> Coach {
    logger.debug("Updating coach: \(id)")

    let result: Coach = try await supabaseManager.client
      .from("coaches")
      .update(updates)
      .eq("id", value: id)
      .select()
      .single()
      .execute()
      .value

    logger.info("Coach updated: \(id)")
    return result
  }

  func fetchInteractions(coachId: String, limit: Int) async throws -> [Interaction] {
    try await logger.fetch("interactions for coach \(coachId)") {
      try await supabaseManager.client
        .from("interactions")
        .select()
        .eq("coach_id", value: coachId)
        .order("occurred_at", ascending: false)
        .limit(limit)
        .execute()
        .value
    }
  }

  func fetchInteractions(schoolId: String, limit: Int) async throws -> [Interaction] {
    try await logger.fetch("interactions for school \(schoolId)") {
      try await supabaseManager.client
        .from("interactions")
        .select()
        .eq("school_id", value: schoolId)
        .order("occurred_at", ascending: false)
        .limit(limit)
        .execute()
        .value
    }
  }
}
