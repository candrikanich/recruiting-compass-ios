import Foundation

enum EventType: String, CaseIterable, Codable, Sendable {
  case showcase
  case camp
  case tournament
  case officialVisit = "official_visit"
  case unofficialVisit = "unofficial_visit"
  case game

  var displayName: String {
    switch self {
    case .showcase: return String(localized: "Showcase")
    case .camp: return String(localized: "Camp")
    case .tournament: return String(localized: "Tournament")
    case .officialVisit: return String(localized: "Official visit")
    case .unofficialVisit: return String(localized: "Unofficial visit")
    case .game: return String(localized: "Game")
    }
  }
}
