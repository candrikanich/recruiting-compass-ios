import Foundation

/// How each list's filters map onto web's shared `saved_searches.filters` shape. Only what web's shape can
/// carry is saved (text, plus division and state for schools); every other iOS filter is left out and is
/// cleared on restore, so applying a saved search always shows exactly what was saved.
extension SchoolFilters {
  var savedSearchFilters: SavedSearchFilters {
    SavedSearchFilters(schools: .init(division: division?.rawValue, state: state))
  }

  /// Something a saved search can actually store: text, division or state.
  var canSaveSearch: Bool {
    !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || division != nil || state != nil
  }

  /// The sort order is a view preference, not part of a search, so it is kept.
  func restoring(_ search: SavedSearch) -> SchoolFilters {
    var restored = SchoolFilters()
    restored.sortBy = sortBy
    restored.searchText = search.query
    restored.division = search.filters.schools?.division.flatMap(Division.init(rawValue:))
    restored.state = search.filters.schools?.state
    return restored
  }
}

extension CoachFilters {
  var savedSearchFilters: SavedSearchFilters {
    SavedSearchFilters(coaches: .init())
  }

  /// Web's coach filter group is empty, so only text can be saved.
  var canSaveSearch: Bool {
    !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  func restoring(_ search: SavedSearch) -> CoachFilters {
    var restored = CoachFilters()
    restored.sortBy = sortBy
    restored.searchText = search.query
    return restored
  }
}
