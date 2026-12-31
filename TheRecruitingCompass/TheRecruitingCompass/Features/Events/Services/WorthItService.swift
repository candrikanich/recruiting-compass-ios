import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "WorthItService")

/// The saved answers and the version of the event they were read from.
struct WorthItColumn: Decodable, Sendable {
  let answers: AnyJSON?
  let updatedAt: String?

  enum CodingKeys: String, CodingKey {
    case answers = "worth_it_answers"
    case updatedAt = "updated_at"
  }
}

protocol WorthItManaging: Sendable {
  func fetch(eventId: String, familyUnitId: String) async throws -> WorthItColumn
  /// Saves only if the event is still at `version`. Nil when it changed in between, or the save was refused.
  func save(_ answers: AnyJSON, over version: String?, eventId: String, familyUnitId: String) async throws -> WorthItColumn?
}

struct WorthItServiceImpl: WorthItManaging {
  private static let columns = "worth_it_answers, updated_at"

  func fetch(eventId: String, familyUnitId: String) async throws -> WorthItColumn {
    try await logger.fetchOne("worth-it answers") {
      try await SupabaseManager.shared.client
        .from("events").select(Self.columns)
        .eq("id", value: eventId).eq("family_unit_id", value: familyUnitId)
        .single().execute().value
    }
  }

  func save(
    _ answers: AnyJSON, over version: String?, eventId: String, familyUnitId: String
  ) async throws -> WorthItColumn? {
    let update = try SupabaseManager.shared.client
      .from("events").update(["worth_it_answers": answers])
      .eq("id", value: eventId).eq("family_unit_id", value: familyUnitId)
    let guarded = version.map { update.eq("updated_at", value: $0) } ?? update.is("updated_at", value: nil)
    let rows: [WorthItColumn] = try await guarded.select(Self.columns).execute().value
    return rows.first
  }
}
