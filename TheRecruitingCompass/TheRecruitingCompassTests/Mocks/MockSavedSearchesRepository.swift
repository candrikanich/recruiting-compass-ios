import Foundation
@testable import TheRecruitingCompass

/// In-memory `SavedSearchesRepository` for view-model tests. Like the real one it only ever acts on the
/// active scope: rows from another family are invisible and never written.
final class MockSavedSearchesRepository: SavedSearchesRepository, @unchecked Sendable {
  private let lock = NSLock()
  private var rows: [SavedSearch]
  private var nextId = 1

  var scope: SavedSearchScope?
  var errorToThrow: SavedSearchesError?
  private(set) var recordedUseIds: [String] = []

  init(
    scope: SavedSearchScope? = SavedSearchScope(userId: "user-1", familyUnitId: "family-1"),
    rows: [SavedSearch] = []
  ) {
    self.scope = scope
    self.rows = rows
  }

  func list() async throws -> [SavedSearch] {
    try withScope { scope in rows.filter { $0.userId == scope.userId && $0.familyUnitId == scope.familyUnitId } }
  }

  func create(_ draft: SavedSearchDraft) async throws -> SavedSearch {
    let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { throw SavedSearchesError.blankName }
    return try withScope { scope in
      let row = SavedSearch(
        id: "saved-\(nextId)", userId: scope.userId, familyUnitId: scope.familyUnitId, name: name,
        description: draft.description, query: draft.query, searchType: draft.searchType, filters: draft.filters
      )
      nextId += 1
      rows.insert(row, at: 0)
      return row
    }
  }

  func delete(id: String) async throws {
    try withScope { scope in
      rows.removeAll { $0.id == id && $0.userId == scope.userId && $0.familyUnitId == scope.familyUnitId }
    }
  }

  func setFavorite(id: String, isFavorite: Bool) async throws -> SavedSearch {
    try replace(id: id) { $0.with(isFavorite: isFavorite) }
  }

  func recordUse(id: String) async throws -> SavedSearch {
    lock.withLock { recordedUseIds.append(id) }
    return try replace(id: id) { $0.with(useCount: $0.useCount + 1) }
  }

  private func replace(id: String, _ change: (SavedSearch) -> SavedSearch) throws -> SavedSearch {
    try withScope { scope in
      guard let index = rows.firstIndex(where: {
        $0.id == id && $0.userId == scope.userId && $0.familyUnitId == scope.familyUnitId
      }) else { throw SavedSearchesError.readOnly }
      rows[index] = change(rows[index])
      return rows[index]
    }
  }

  private func withScope<T>(_ body: (SavedSearchScope) throws -> T) throws -> T {
    try lock.withLock {
      if let errorToThrow { throw errorToThrow }
      guard let scope else { throw SavedSearchesError.noActiveFamily }
      return try body(scope)
    }
  }
}

extension SavedSearch {
  fileprivate func with(isFavorite: Bool? = nil, useCount: Int? = nil) -> SavedSearch {
    SavedSearch(
      id: id, userId: userId, familyUnitId: familyUnitId, name: name, description: description, query: query,
      searchType: searchType, filters: filters, isFavorite: isFavorite ?? self.isFavorite,
      useCount: useCount ?? self.useCount, lastUsedAt: lastUsedAt, createdAt: createdAt, updatedAt: updatedAt
    )
  }
}
