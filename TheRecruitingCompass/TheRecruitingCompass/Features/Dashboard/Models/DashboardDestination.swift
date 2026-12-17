import Foundation

enum DashboardDestination: String, Identifiable {
  case offers
  case accepted
  case suggestions
  case familyManagement

  var id: String { rawValue }

  var title: String {
    switch self {
    case .offers: return "Offers"
    case .accepted: return "Accepted Offers"
    case .suggestions: return "Action Items"
    case .familyManagement: return "Family management"
    }
  }
}
