import Foundation

enum ActivityDateRange: String, CaseIterable, Sendable {
  case all
  case week
  case month
  case quarter

  var label: String {
    switch self {
    case .all: return String(localized: "All time")
    case .week: return String(localized: "Last 7 days")
    case .month: return String(localized: "Last 30 days")
    case .quarter: return String(localized: "Last 90 days")
    }
  }

  var daysAgo: Int? {
    switch self {
    case .all: return nil
    case .week: return 7
    case .month: return 30
    case .quarter: return 90
    }
  }
}
