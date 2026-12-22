import Foundation

/// A record type global search covers. Metrics are left out on both platforms (decided 2026-12-18, #836).
enum SearchResultType: String, CaseIterable, Sendable {
  case schools, coaches, interactions, events

  var title: String {
    switch self {
    case .schools: return String(localized: "Schools")
    case .coaches: return String(localized: "Coaches")
    case .interactions: return String(localized: "Interactions")
    case .events: return String(localized: "Events")
    }
  }

  var systemImage: String { AppDestination(rawValue: rawValue)?.systemImage ?? "magnifyingglass" }
}

/// The chip row above the results: everything, or one record type.
enum SearchScope: Hashable, CaseIterable, Identifiable, Sendable {
  case all
  case only(SearchResultType)

  static let allCases: [SearchScope] = [.all] + SearchResultType.allCases.map(SearchScope.only)

  var id: String { title }

  var title: String {
    switch self {
    case .all: return String(localized: "All")
    case .only(let type): return type.title
    }
  }

  var types: [SearchResultType] {
    switch self {
    case .all: return SearchResultType.allCases
    case .only(let type): return [type]
    }
  }
}

/// Who the search reads for: the family's shared records, and the athlete whose events the Events list shows.
struct SearchContext: Equatable, Sendable {
  let familyUnitId: String
  /// Events are scoped by user like the Events list (events.family_unit_id is nullable). nil skips events.
  let eventsUserId: String?
}

/// One search result row, with where tapping it goes.
struct GlobalSearchHit: Identifiable, Equatable, Sendable {
  let type: SearchResultType
  let recordId: String
  let title: String
  let subtitle: String?

  var id: String { "\(type.rawValue):\(recordId)" }

  /// Opens the record in its own tab (or More stack), the same way a push tap does.
  var route: SidebarRoute {
    switch type {
    case .schools: return SidebarRoute(destination: .schools, recordId: recordId)
    case .coaches: return SidebarRoute(destination: .coaches, recordId: recordId)
    case .interactions: return SidebarRoute(destination: .interactions, recordId: recordId)
    case .events: return SidebarRoute(destination: .calendar, morePath: [.eventDetail(eventId: recordId)])
    }
  }
}

/// Results by type. A type that failed to load is listed in `failed`, never shown as having no matches.
struct GlobalSearchResults: Equatable, Sendable {
  var hits: [SearchResultType: [GlobalSearchHit]] = [:]
  var failed: Set<SearchResultType> = []

  var hasNoMatches: Bool { failed.isEmpty && hits.values.allSatisfy(\.isEmpty) }

  func allFailed(of types: [SearchResultType]) -> Bool { !types.isEmpty && types.allSatisfy(failed.contains) }
}

/// Turns typed text into terms that are safe inside a PostgREST `or()` filter.
enum SearchQuery {
  /// Characters that are PostgREST filter syntax (`,` `(` `)` `"` `\\`) or LIKE wildcards (`%` `*`).
  private static let reserved = CharacterSet(charactersIn: ",()\"\\%*")

  /// The text with reserved characters turned into spaces and runs of whitespace collapsed; "" when nothing is left.
  static func sanitized(_ text: String) -> String {
    words(text).joined(separator: " ")
  }

  static func words(_ text: String) -> [String] {
    text.unicodeScalars
      .map { reserved.contains($0) ? " " : String($0) }
      .joined()
      .split(whereSeparator: \.isWhitespace)
      .map(String.init)
  }

  /// `col.ilike.%term%` for each column, joined for `or()`: a row matches when any column contains the term.
  static func anyColumnContains(_ columns: [String], term: String) -> String {
    columns.map { "\($0).ilike.%\(term)%" }.joined(separator: ",")
  }
}
