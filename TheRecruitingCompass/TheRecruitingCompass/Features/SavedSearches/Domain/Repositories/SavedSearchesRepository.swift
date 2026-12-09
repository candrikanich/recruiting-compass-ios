import Foundation

/// Why a saved-search call failed. `userMessage` is the only text a screen should show; the underlying
/// Postgres or network error goes to the log, never to the user.
enum SavedSearchesError: Error, Equatable, LocalizedError {
  case noActiveFamily
  case blankName
  /// The family is read-only (billing write gate): the server refused, or changed no row.
  case readOnly
  case loadFailed
  case saveFailed
  case deleteFailed
  case updateFailed

  /// Same sentences as web's `useSavedSearches` so both platforms read alike.
  var userMessage: String {
    switch self {
    case .noActiveFamily: String(localized: "Pick a family before saving searches.")
    case .blankName: String(localized: "Give this search a name.")
    case .readOnly: String(localized: "That change wasn't saved because this family is read-only right now.")
    case .loadFailed: String(localized: "Couldn't load your saved searches. Try again in a moment.")
    case .saveFailed: String(localized: "Couldn't save that search. Try again in a moment.")
    case .deleteFailed: String(localized: "Couldn't delete that search. Try again in a moment.")
    case .updateFailed: String(localized: "Couldn't update that search. Try again in a moment.")
    }
  }

  var errorDescription: String? { userMessage }
}

/// The user's saved searches within the active family, synced with web's `saved_searches` table.
/// Every call is scoped to the active user and family; none takes either as a parameter.
protocol SavedSearchesRepository: Sendable {
  /// Every saved search for the active user and family, newest update first. A row that can't be read is
  /// skipped, not fatal. Callers hide unsupported types with `visibleOnIOS`.
  func list() async throws -> [SavedSearch]
  func create(_ draft: SavedSearchDraft) async throws -> SavedSearch
  func delete(id: String) async throws
  func setFavorite(id: String, isFavorite: Bool) async throws -> SavedSearch
  /// Bumps `use_count` through web's atomic `record_saved_search_use` RPC.
  func recordUse(id: String) async throws -> SavedSearch
}
