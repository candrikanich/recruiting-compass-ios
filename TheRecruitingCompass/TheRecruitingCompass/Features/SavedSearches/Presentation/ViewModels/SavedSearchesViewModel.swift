import Foundation
import Observation
import os

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SavedSearches")

/// State behind one list's "Saved" menu and its recent-search suggestions. One instance per list; the list
/// view owns the search text and filters and uses `SchoolFilters.restoring(_:)` / `CoachFilters.restoring(_:)`
/// to apply what `recordUse` was called for.
@MainActor
@Observable
final class SavedSearchesViewModel {
  nonisolated deinit {}

  enum Phase: Equatable {
    case loading
    case loaded
    case failed(String)
  }

  let list: RecentSearchList
  private(set) var phase: Phase = .loading
  /// This list's saved searches, favorites first, then newest update first (the repository's order).
  private(set) var searches: [SavedSearch] = []
  private(set) var recents: [String]
  /// Why the last save failed; the save dialog shows it and keeps the typed name.
  private(set) var saveError: String?
  /// Why the last delete or favorite change failed.
  var actionError: String?

  /// Deleting a saved search stays allowed on a read-only plan, as on web.
  let writeGate = WriteGate()
  private let repository: any SavedSearchesRepository
  private let recentStore: RecentSearchesStore

  init(list: RecentSearchList, repository: any SavedSearchesRepository, recents: RecentSearchesStore = .shared) {
    self.list = list
    self.repository = repository
    self.recentStore = recents
    self.recents = recents.recents(for: list)
  }

  private var type: SavedSearchType { list == .schools ? .schools : .coaches }

  // MARK: - Saved searches

  func load() async {
    if searches.isEmpty { phase = .loading }
    do {
      searches = arrange(try await repository.list())
      phase = .loaded
    } catch {
      searches = []
      phase = .failed(message(for: error, fallback: .loadFailed))
    }
  }

  /// A family switch: rows of the family just left must not stay tappable, because `record_saved_search_use`
  /// takes only an id and would bump a row in that family.
  func familyDidChange() async {
    searches = []
    phase = .loading
    await load()
  }

  /// Returns whether it saved; on failure `saveError` says why and the dialog stays open.
  func save(name: String, description: String?, query: String, filters: SavedSearchFilters) async -> Bool {
    saveError = nil
    let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedName.isEmpty else {
      saveError = SavedSearchesError.blankName.userMessage
      return false
    }
    let note = description?.trimmingCharacters(in: .whitespacesAndNewlines)
    let draft = SavedSearchDraft(
      name: trimmedName, description: note?.isEmpty == false ? note : nil, query: query,
      searchType: type, filters: filters
    )
    do {
      let created = try await repository.create(draft)
      searches = arrange([created] + searches)
      phase = .loaded
      return true
    } catch {
      saveError = message(for: error, fallback: .saveFailed)
      return false
    }
  }

  func clearSaveError() { saveError = nil }

  /// Counts one use. The caller has already applied the search, so a failure here is logged and never shown:
  /// the user got what they asked for.
  func recordUse(_ search: SavedSearch) async {
    do {
      let updated = try await repository.recordUse(id: search.id)
      replace(updated)
    } catch {
      logger.error("Record saved search use failed: \(error.localizedDescription)")
    }
  }

  func toggleFavorite(_ search: SavedSearch) async {
    actionError = nil
    // Tapped inside a sheet, which has its own place for errors and would hide the notice behind it.
    guard await !writeGate.isStillReadOnly() else {
      actionError = writeGate.noticeMessage
      return
    }
    do {
      replace(try await repository.setFavorite(id: search.id, isFavorite: !search.isFavorite))
    } catch {
      actionError = message(for: error, fallback: .updateFailed)
    }
  }

  func delete(_ search: SavedSearch) async {
    actionError = nil
    do {
      try await repository.delete(id: search.id)
      searches.removeAll { $0.id == search.id }
    } catch {
      actionError = message(for: error, fallback: .deleteFailed)
    }
  }

  // MARK: - Recent searches (this device only)

  func recordRecent(_ text: String) {
    recentStore.record(text, for: list)
    recents = recentStore.recents(for: list)
  }

  func clearRecents() {
    recentStore.clear(list)
    recents = []
  }

  // MARK: - Helpers

  private func replace(_ updated: SavedSearch) {
    searches = arrange(searches.map { $0.id == updated.id ? updated : $0 })
  }

  /// Hides types iOS can't apply and types that belong to the other list; favorites first, otherwise the
  /// order given (stable).
  private func arrange(_ rows: [SavedSearch]) -> [SavedSearch] {
    let mine = rows.visibleOnIOS.filter { $0.searchType == type || $0.searchType == .all }
    return mine.filter(\.isFavorite) + mine.filter { !$0.isFavorite }
  }

  private func message(for error: Error, fallback: SavedSearchesError) -> String {
    let reason = error as? SavedSearchesError ?? fallback
    return reason == .readOnly && writeGate.isReadOnly() ? writeGate.noticeMessage : reason.userMessage
  }
}
