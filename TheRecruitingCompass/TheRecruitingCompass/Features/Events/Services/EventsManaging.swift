import Foundation

/// A lightweight school summary used in event and coach pickers, avoiding a full `School` fetch.
struct SchoolSummary: Codable, Identifiable, Sendable {
  /// Supabase school UUID.
  let id: String
  /// The school's display name.
  let name: String
  /// Optional city/state location string.
  let location: String?
}

/// Service contract for recruiting event CRUD operations, performance metrics, and related entity lookups.
protocol EventsManaging: Sendable {
  /// Creates a new event record and returns the fully populated entity.
  func createEvent(_ request: CreateEventRequest) async throws -> FullEvent
  /// Returns a single event by ID, scoped to the given user.
  func fetchEvent(id: String, userId: String) async throws -> FullEvent
  /// Returns all events belonging to the given user.
  func fetchEvents(userId: String) async throws -> [FullEvent]
  /// Returns the user's official and unofficial visit events, past and future, as `school_id` + `start_date`.
  func fetchVisitEvents(userId: String) async throws -> [SchoolVisitEvent]
  /// Applies updates to an existing event and returns the updated entity.
  func updateEvent(id: String, request: EventUpdateRequest) async throws -> FullEvent
  /// Permanently deletes an event and all associated performance metrics.
  func deleteEvent(id: String) async throws
  /// Returns school summaries for the event form's school picker. Scoped by
  /// `family_unit_id` to match the canonical Schools list (and the web app) —
  /// the picker shows every school the family is tracking.
  func fetchSchools(familyUnitId: String) async throws -> [SchoolSummary]
  /// Creates a minimal school record inline from the event form. Writes both
  /// `user_id` and `family_unit_id` so the new school shows up in the
  /// family-scoped Schools list and this picker. Throws `FamilyUnitID.MissingError` when there is no family.
  func createSchool(
    name: String,
    location: String?,
    userId: String,
    familyUnitId: String?
  ) async throws -> SchoolSummary
  /// Returns every coach the family has saved, at any school.
  func fetchCoaches(familyUnitId: String) async throws -> [Coach]
  /// Returns the schools on an event's "Schools at this event" list.
  func fetchListedSchools(eventId: String) async throws -> [ListedSchool]
  /// Returns what the family has logged with coaches about an event.
  func fetchContacts(eventId: String) async throws -> [EventContact]
  /// Returns the athlete's `primary_sport`, or nil when they haven't chosen one.
  func fetchSport(userId: String) async throws -> String?
  /// Returns all performance metrics logged for a specific event.
  func fetchMetrics(eventId: String, userId: String) async throws -> [PerformanceMetric]
  /// Adds a performance metric to an event and returns the persisted entity.
  func createMetric(_ request: CreateMetricRequest) async throws -> PerformanceMetric
  /// Deletes a performance metric by ID.
  func deleteMetric(id: String) async throws
  /// Logs a coach interaction generated during or after an event.
  func createInteraction(_ request: InteractionCreateRequest) async throws
}
