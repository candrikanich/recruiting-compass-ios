import Foundation

enum DashboardDestination: String, Identifiable {
  case offers
  case accepted
  case familyManagement

  var id: String { rawValue }

  var title: String {
    switch self {
    case .offers: return "Offers"
    case .accepted: return "Accepted offers"
    case .familyManagement: return "Family management"
    }
  }
}
