import Foundation
import OSLog
import Supabase

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "EventsService"
)

final class EventsServiceImpl: EventsManaging, Sendable {
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager = .shared) {
    self.supabaseManager = supabaseManager
  }

  func createEvent(_ request: CreateEventRequest) async throws -> FullEvent {
    let actor = await RetentionAnalytics.shared.actorId
    logger.debug("Creating event: \(request.name)")
    do {
      let result: FullEvent = try await supabaseManager.client.insertOrRetry(request, into: "events")
      logger.info("Event created: \(result.id)")
      await RetentionAnalytics.shared.recordAction(.event, by: actor)
      return result
    } catch {
      logger.error("createEvent failed: \(error.localizedDescription)")
      throw error
    }
  }

  func fetchEvent(id: String, userId: String) async throws -> FullEvent {
    try await logger.fetchOne("event \(id)") {
      try await supabaseManager.client
        .from("events")
        .select()
        .eq("id", value: id)
        .eq("user_id", value: userId)
        .single()
        .execute()
        .value
    }
  }

  func fetchEvents(userId: String) async throws -> [FullEvent] {
    try await logger.fetch("events") {
      try await supabaseManager.client
        .from("events")
        .select()
        .eq("user_id", value: userId)
        .order("start_date", ascending: false)
        .execute()
        .value
    }
  }

  func fetchVisitEvents(userId: String) async throws -> [SchoolVisitEvent] {
    try await logger.fetch("visit events") {
      try await supabaseManager.client
        .from("events")
        .select("school_id, start_date")
        .eq("user_id", value: userId)
        .in("type", values: [EventType.officialVisit.rawValue, EventType.unofficialVisit.rawValue])
        .execute()
        .value
    }
  }

  func fetchSchools(familyUnitId: String) async throws -> [SchoolSummary] {
    try await logger.fetch("schools") {
      try await supabaseManager.client
        .from("schools")
        .select("id, name, location")
        .eq("family_unit_id", value: familyUnitId)
        .order("name")
        .execute()
        .value
    }
  }

  func updateEvent(id: String, request: EventUpdateRequest) async throws -> FullEvent {
    logger.debug("Updating event: \(id)")
    do {
      let result: FullEvent = try await supabaseManager.client
        .from("events")
        .update(request)
        .eq("id", value: id)
        .select()
        .single()
        .execute()
        .value
      logger.info("Event updated: \(result.id)")
      return result
    } catch {
      logger.error("updateEvent \(id) failed: \(error.localizedDescription)")
      throw error
    }
  }

  func deleteEvent(id: String) async throws {
    logger.debug("Deleting event: \(id)")
    do {
      try await supabaseManager.client
        .from("events")
        .delete()
        .eq("id", value: id)
        .executeChangingRows()
      logger.info("Event deleted: \(id)")
    } catch {
      logger.error("deleteEvent \(id) failed: \(error.localizedDescription)")
      throw error
    }
  }

  func fetchCoaches(familyUnitId: String) async throws -> [Coach] {
    try await logger.fetch("coaches") {
      try await supabaseManager.client
        .from("coaches").select()
        .eq("family_unit_id", value: familyUnitId).order("last_name")
        .execute().value
    }
  }

  func fetchListedSchools(eventId: String) async throws -> [ListedSchool] {
    try await logger.fetch("listed schools") {
      try await supabaseManager.client
        .from("event_schools").select("school_id").eq("event_id", value: eventId)
        .execute().value
    }
  }

  func fetchContacts(eventId: String) async throws -> [EventContact] {
    try await logger.fetch("event contacts") {
      try await supabaseManager.client
        .from("interactions").select("coach_id, type, direction, occurred_at").eq("event_id", value: eventId)
        .execute().value
    }
  }

  func fetchSport(userId: String) async throws -> String? {
    let preferences = PreferenceServiceImpl(supabaseManager: supabaseManager)
    let details: PlayerDetails? = try await preferences.fetchPreferences(category: .player, userId: userId)
    return details?.primarySport
  }

  func fetchMetrics(eventId: String, userId: String) async throws -> [PerformanceMetric] {
    try await logger.fetch("metrics") {
      try await supabaseManager.client
        .from("performance_metrics")
        .select()
        .eq("event_id", value: eventId)
        .eq("user_id", value: userId)
        .execute()
        .value
    }
  }

  func createMetric(_ request: CreateMetricRequest) async throws -> PerformanceMetric {
    logger.debug("Creating metric: \(request.metricType)")
    do {
      let result: PerformanceMetric = try await supabaseManager.client
        .from("performance_metrics")
        .insert(request)
        .select()
        .single()
        .execute()
        .value
      logger.info("Metric created: \(result.id)")
      return result
    } catch {
      logger.error("createMetric failed: \(error.localizedDescription)")
      throw error
    }
  }

  func deleteMetric(id: String) async throws {
    logger.debug("Deleting metric: \(id)")
    do {
      try await supabaseManager.client
        .from("performance_metrics")
        .delete()
        .eq("id", value: id)
        .executeChangingRows()
      logger.info("Metric deleted: \(id)")
    } catch {
      logger.error("deleteMetric \(id) failed: \(error.localizedDescription)")
      throw error
    }
  }

  func createInteraction(_ request: InteractionCreateRequest) async throws {
    let actor = await RetentionAnalytics.shared.actorId
    logger.debug("Creating interaction for event: \(request.eventId ?? "none")")
    do {
      let _: Interaction = try await supabaseManager.client.insertOrRetry(request, into: "interactions")
      logger.info("Interaction created for event: \(request.eventId ?? "none")")
      RecordAnalytics.interactionLogged(type: request.type)
      await RetentionAnalytics.shared.recordAction(.interaction, by: actor)
    } catch {
      logger.error("createInteraction failed: \(error.localizedDescription)")
      throw error
    }
  }

  func createSchool(
    name: String,
    location: String?,
    userId: String,
    familyUnitId: String?
  ) async throws -> SchoolSummary {
    let actor = await RetentionAnalytics.shared.actorId
    logger.debug("Creating school: \(name)")

    let request = CreateSchoolRequest(
      name: name,
      location: location,
      userId: userId,
      familyUnitId: try FamilyUnitID.require(familyUnitId),
      status: SchoolStatus.researching.rawValue
    )
    do {
      let result: SchoolSummary = try await supabaseManager.client
        .from("schools")
        .insert(request)
        .select("id, name, location")
        .single()
        .execute()
        .value
      logger.info("School created: \(result.id)")
      RecordAnalytics.schoolAdded(division: nil)
      await RetentionAnalytics.shared.recordAction(.school, by: actor)
      return result
    } catch {
      logger.error("createSchool failed: \(error.localizedDescription)")
      throw error
    }
  }
}
