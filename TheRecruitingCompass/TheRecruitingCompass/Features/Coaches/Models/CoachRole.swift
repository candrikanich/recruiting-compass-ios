import SwiftUI

enum CoachRole: String, Codable, CaseIterable, Sendable {
  case head = "head"
  case assistant = "assistant"
  case recruiting = "recruiting"

  var displayName: String {
    switch self {
    case .head: return String(localized: "Head coach")
    case .assistant: return String(localized: "Assistant coach")
    case .recruiting: return String(localized: "Recruiting coordinator")
    }
  }

  var badgeColor: Color {
    switch self {
    case .head: return .accentPrimary
    case .assistant: return .successGreen
    case .recruiting: return .amberGold
    }
  }
}
