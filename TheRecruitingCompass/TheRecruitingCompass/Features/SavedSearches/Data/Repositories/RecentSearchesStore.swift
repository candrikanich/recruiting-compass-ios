import Foundation

/// Which list a recent search belongs to.
enum RecentSearchList: String, Sendable, CaseIterable {
  case schools
  case coaches
  /// The Search tab.
  case global
}

/// Recent search text, kept on this device only (UserDefaults): the last 10 per list, newest first. It never
/// syncs and never touches the network, so no query text reaches the server from iOS. Cleared on sign-out.
struct RecentSearchesStore: @unchecked Sendable {
  static let limit = 10
  static let shared = RecentSearchesStore()
  private static let keyPrefix = "recentSearches.v1."

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  func recents(for list: RecentSearchList) -> [String] {
    defaults.stringArray(forKey: Self.key(for: list)) ?? []
  }

  /// Blank text is ignored; repeating a search (any letter case) moves it to the front instead of duplicating it.
  func record(_ text: String, for list: RecentSearchList) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    let others = recents(for: list).filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
    defaults.set(Array(([trimmed] + others).prefix(Self.limit)), forKey: Self.key(for: list))
  }

  func clear(_ list: RecentSearchList) {
    defaults.removeObject(forKey: Self.key(for: list))
  }

  /// Sign-out: drops every list, including any key a later build added under the same prefix.
  func clearAll() {
    for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.keyPrefix) {
      defaults.removeObject(forKey: key)
    }
  }

  private static func key(for list: RecentSearchList) -> String { keyPrefix + list.rawValue }
}
