import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "EventStepsService")

/// Reads and writes `event_step_progress`. The family can read it; only its athlete can change it.
protocol EventStepsManaging: Sendable {
  func fetchProgress(eventId: String, familyUnitId: String) async throws -> [EventStepRecord]
  /// Every event's saved steps, by event id.
  func fetchProgress(familyUnitId: String) async throws -> [String: [EventStepRecord]]
  func add(_ record: EventStepRecord, eventId: String, familyUnitId: String) async throws
  func remove(stepKey: String, eventId: String, familyUnitId: String) async throws
}

struct EventStepsServiceImpl: EventStepsManaging {
  private static let table = "event_step_progress"

  private struct FamilyRow: Decodable {
    let eventId: String
    let record: EventStepRecord

    enum CodingKeys: String, CodingKey { case eventId = "event_id" }

    init(from decoder: Decoder) throws {
      eventId = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .eventId)
      record = try EventStepRecord(from: decoder)
    }
  }

  private struct NewRow: Encodable {
    let event_id: String
    let family_unit_id: String
    let step_key: String
    let status: String
    let due_on: String
  }

  func fetchProgress(eventId: String, familyUnitId: String) async throws -> [EventStepRecord] {
    try await logger.fetch("event steps") {
      try await SupabaseManager.shared.client
        .from(Self.table).select("step_key, status, due_on")
        .eq("event_id", value: eventId).eq("family_unit_id", value: familyUnitId)
        .execute().value
    }
  }

  func fetchProgress(familyUnitId: String) async throws -> [String: [EventStepRecord]] {
    let rows: [FamilyRow] = try await logger.fetch("family event steps") {
      try await SupabaseManager.shared.client
        .from(Self.table).select("event_id, step_key, status, due_on")
        .eq("family_unit_id", value: familyUnitId).order("recorded_at", ascending: false)
        .execute().value
    }
    return Dictionary(grouping: rows, by: \.eventId).mapValues { $0.map(\.record) }
  }

  func add(_ record: EventStepRecord, eventId: String, familyUnitId: String) async throws {
    try await SupabaseManager.shared.client
      .from(Self.table)
      .insert(NewRow(
        event_id: eventId, family_unit_id: familyUnitId, step_key: record.stepKey, status: record.status.rawValue,
        due_on: record.dueOn))
      .execute()
  }

  func remove(stepKey: String, eventId: String, familyUnitId: String) async throws {
    try await SupabaseManager.shared.client
      .from(Self.table).delete()
      .eq("event_id", value: eventId).eq("family_unit_id", value: familyUnitId).eq("step_key", value: stepKey)
      .executeChangingRows()
  }
}
