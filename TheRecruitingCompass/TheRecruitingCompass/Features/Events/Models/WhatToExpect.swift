import Foundation

/// How a camp or showcase day often goes, ported from web `domain/events/whatToExpect.ts`. The copy is in
/// `what-to-expect.json`, keyed by sport; web owns it (as `content/what-to-expect/events.json`), so change it there
/// and copy it here.
enum WhatToExpect {
  struct Content: Decodable {
    let eventTypes: [String]
    let formatNote: String
    let general: [Part]
    /// Keyed by the sport's name in the app. A sport not listed gets `general`.
    let sports: [String: [Part]]
  }

  struct Part: Decodable, Identifiable, Equatable {
    let title: String
    let text: String

    var id: String { title }
  }

  struct Guide: Equatable {
    /// Set only when the sport has its own version.
    let sport: String?
    let formatNote: String
    let parts: [Part]
  }

  /// Nil only if the bundled file is broken, which `WhatToExpectTests` would catch.
  static let content: Content? = {
    guard let url = Bundle.main.url(forResource: "what-to-expect", withExtension: "json")
      ?? Bundle.main.url(forResource: "what-to-expect", withExtension: "json", subdirectory: "Resources"),
      let data = try? Data(contentsOf: url)
    else { return nil }
    return try? JSONDecoder().decode(Content.self, from: data)
  }()

  /// Nil for events that have no guide, such as a game or a visit.
  static func guide(forEventType type: String, sport: String?) -> Guide? {
    guard let content, content.eventTypes.contains(type) else { return nil }
    let wanted = sport?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let own = content.sports.first { $0.key.lowercased() == wanted }
    return Guide(sport: own?.key, formatNote: content.formatNote, parts: own?.value ?? content.general)
  }
}
