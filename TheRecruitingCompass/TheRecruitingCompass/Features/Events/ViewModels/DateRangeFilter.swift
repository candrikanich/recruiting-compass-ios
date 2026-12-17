import Foundation

enum DateRangeFilter: String, CaseIterable {
  case all = "All Dates"
  case upcoming = "Upcoming"
  case past = "Past"
  case thisMonth = "This Month"
  case nextMonth = "Next Month"

  var displayName: String {
    switch self {
    case .all: return String(localized: "All dates")
    case .upcoming: return String(localized: "Upcoming")
    case .past: return String(localized: "Past")
    case .thisMonth: return String(localized: "This month")
    case .nextMonth: return String(localized: "Next month")
    }
  }
}
