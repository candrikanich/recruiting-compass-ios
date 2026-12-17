import SwiftUI

/// Type of duplicate match detected
enum DuplicateMatchType: String, CaseIterable, Sendable {
  case name = "name"
  case domain = "domain"
  case ncaaId = "ncaa_id"

  var displayLabel: String {
    switch self {
    case .name: return String(localized: "Name Match")
    case .domain: return String(localized: "Website Domain")
    case .ncaaId: return String(localized: "NCAA ID")
    }
  }

  var badgeColor: Color {
    switch self {
    case .name: return Color.errorRed
    case .domain: return Color.amberGold
    case .ncaaId: return Color.warningOrange
    }
  }

  var priority: Int {
    switch self {
    case .name: return 1      // Highest priority
    case .domain: return 2
    case .ncaaId: return 3     // Lowest priority
    }
  }
}
