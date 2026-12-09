import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SavedSearches")

/// Who a saved-search call acts for: the signed-in user inside the family they have selected.
struct SavedSearchScope: Sendable, Equatable {
  let userId: String
  let familyUnitId: String
}

/// Supabase-backed `SavedSearchesRepository`. Prod RLS lets a multi-family user read every one of their
/// families' rows, so the `user_id` and `family_unit_id` filters here are what keep a call to the active family.
final class SavedSearchesRepositoryImpl: SavedSearchesRepository, Sendable {
  private let client: SupabaseClient
  private let scope: @Sendable () async -> SavedSearchScope?

  init(client: SupabaseClient, scope: @escaping @Sendable () async -> SavedSearchScope?) {
    self.client = client
    self.scope = scope
  }

  private static let table = "saved_searches"
  /// Postgres `insufficient_privilege`: what a write-gated insert against a read-only family returns.
  private static let rlsDeniedCode = "42501"

  func list() async throws -> [SavedSearch] {
    let scope = try await requireScope()
    do {
      let rows: [LossyRow<SavedSearch>] = try await client
        .from(Self.table)
        .select()
        .eq("user_id", value: scope.userId)
        .eq("family_unit_id", value: scope.familyUnitId)
        .order("updated_at", ascending: false)
        .execute()
        .value
      let searches = rows.compactMap(\.value)
      if searches.count != rows.count {
        logger.warning("Skipped \(rows.count - searches.count) saved searches that couldn't be read")
      }
      return searches
    } catch {
      logger.error("Load saved searches failed: \(error.localizedDescription)")
      throw SavedSearchesError.loadFailed
    }
  }

  func create(_ draft: SavedSearchDraft) async throws -> SavedSearch {
    let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { throw SavedSearchesError.blankName }
    let scope = try await requireScope()
    let description = draft.description?.trimmingCharacters(in: .whitespacesAndNewlines)
    let payload = InsertPayload(
      userId: scope.userId, familyUnitId: scope.familyUnitId, name: name,
      description: (description?.isEmpty ?? true) ? nil : description,
      query: draft.query, searchType: draft.searchType, filters: draft.filters
    )
    do {
      return try await client.from(Self.table).insert(payload).select().single().execute().value
    } catch {
      logger.error("Save search failed: \(error.localizedDescription)")
      throw Self.isRlsDenied(error) ? SavedSearchesError.readOnly : .saveFailed
    }
  }

  func delete(id: String) async throws {
    let scope = try await requireScope()
    do {
      try await client
        .from(Self.table)
        .delete()
        .eq("id", value: id)
        .eq("user_id", value: scope.userId)
        .eq("family_unit_id", value: scope.familyUnitId)
        .execute()
    } catch {
      logger.error("Delete saved search failed: \(error.localizedDescription)")
      throw SavedSearchesError.deleteFailed
    }
  }

  func setFavorite(id: String, isFavorite: Bool) async throws -> SavedSearch {
    let scope = try await requireScope()
    let rows: [SavedSearch]
    do {
      rows = try await client
        .from(Self.table)
        .update(["is_favorite": isFavorite])
        .eq("id", value: id)
        .eq("user_id", value: scope.userId)
        .eq("family_unit_id", value: scope.familyUnitId)
        .select()
        .execute()
        .value
    } catch {
      logger.error("Toggle favorite failed: \(error.localizedDescription)")
      throw SavedSearchesError.updateFailed
    }
    return try Self.updatedRow(rows)
  }

  func recordUse(id: String) async throws -> SavedSearch {
    _ = try await requireScope()
    let rows: [SavedSearch]
    do {
      rows = try await client.rpc("record_saved_search_use", params: ["p_id": id]).execute().value
    } catch {
      logger.error("Record saved search use failed: \(error.localizedDescription)")
      throw SavedSearchesError.updateFailed
    }
    return try Self.updatedRow(rows)
  }

  private func requireScope() async throws -> SavedSearchScope {
    guard let scope = await scope() else { throw SavedSearchesError.noActiveFamily }
    return scope
  }

  /// A write-gated update against a read-only family returns no error and changes no row, so an empty
  /// result is the only signal.
  private static func updatedRow(_ rows: [SavedSearch]) throws -> SavedSearch {
    guard let row = rows.first else { throw SavedSearchesError.readOnly }
    return row
  }

  private static func isRlsDenied(_ error: Error) -> Bool {
    (error as? PostgrestError)?.code == rlsDeniedCode
  }

  private struct InsertPayload: Encodable {
    let userId: String
    let familyUnitId: String
    let name: String
    let description: String?
    let query: String
    let searchType: SavedSearchType
    let filters: SavedSearchFilters

    enum CodingKeys: String, CodingKey {
      case name, description, query, filters
      case userId = "user_id"
      case familyUnitId = "family_unit_id"
      case searchType = "search_type"
    }
  }
}

/// Decodes one array element without failing the array: a row this build can't read becomes `nil`.
private struct LossyRow<Value: Decodable>: Decodable {
  let value: Value?
  init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}
