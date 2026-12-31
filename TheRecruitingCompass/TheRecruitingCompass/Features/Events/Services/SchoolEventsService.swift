import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SchoolEventsService")

/// A school the family listed for an event.
struct ListedSchoolEvent: Decodable, Sendable {
  /// `confirmed`, `expected` (advertised) or `unknown`.
  let attendance: String
  let event: FullEvent?
}

protocol SchoolEventsManaging: Sendable {
  /// Events that name this school as their own.
  func fetchOwnEvents(schoolId: String) async throws -> [FullEvent]
  /// Events that list this school among others.
  func fetchListedEvents(schoolId: String) async throws -> [ListedSchoolEvent]
}

struct SchoolEventsServiceImpl: SchoolEventsManaging {
  func fetchOwnEvents(schoolId: String) async throws -> [FullEvent] {
    try await logger.fetch("school's own events") {
      try await SupabaseManager.shared.client
        .from("events").select().eq("school_id", value: schoolId).execute().value
    }
  }

  func fetchListedEvents(schoolId: String) async throws -> [ListedSchoolEvent] {
    try await logger.fetch("events listing this school") {
      try await SupabaseManager.shared.client
        .from("event_schools").select("attendance, event:events(*)").eq("school_id", value: schoolId).execute().value
    }
  }
}
