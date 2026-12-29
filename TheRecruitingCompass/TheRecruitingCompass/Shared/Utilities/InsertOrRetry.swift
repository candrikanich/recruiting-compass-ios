import Foundation
import Supabase

/// A create request that can carry an id chosen by its form, so trying again after a lost reply can't add a second copy.
protocol RetryableCreate: Encodable, Sendable {
  /// Nil lets the database pick the id, as before.
  var id: String? { get }
  /// Written on insert only.
  static var ownerColumns: Set<String> { get }
  static var columns: [String] { get }
  /// Limits a retry to a record this person's earlier attempt could have created.
  var retryMatch: [String: String] { get }
}

extension RetryableCreate {
  /// One per entry. Reusing an id for a different entry would overwrite the earlier record.
  static func newID() -> String { UUID().uuidString.lowercased() }

  /// What a retry writes: every column except the owner's, with blanks as null so a value cleared before trying
  /// again doesn't survive.
  func retryValues() throws -> [String: AnyJSON] {
    let encoded = try JSONDecoder().decode([String: AnyJSON].self, from: JSONEncoder().encode(self))
    let names = Self.columns.filter { $0 != "id" && !Self.ownerColumns.contains($0) }
    return Dictionary(uniqueKeysWithValues: names.map { ($0, encoded[$0] ?? .null) })
  }
}

/// The id exists, but not on a record this person could have just created.
struct RetryRefusedError: Error {}

extension SupabaseClient {
  /// Inserts a record. If the insert is refused because its id exists, an earlier attempt was saved and only its reply
  /// was lost, so that record is updated instead.
  func insertOrRetry<Request: RetryableCreate, Row: Decodable & Sendable>(
    _ request: Request, into table: String
  ) async throws -> Row {
    do {
      return try await from(table).insert(request).select().single().execute().value
    } catch let error as PostgrestError where error.code == "23505" && error.message.contains("\(table)_pkey") {
      guard let id = request.id else { throw error }
      var update = try from(table).update(request.retryValues()).eq("id", value: id)
      for (column, value) in request.retryMatch { update = update.eq(column, value: value) }
      let saved: [Row] = try await update.select().execute().value
      guard let row = saved.first else { throw RetryRefusedError() }
      return row
    }
  }
}
