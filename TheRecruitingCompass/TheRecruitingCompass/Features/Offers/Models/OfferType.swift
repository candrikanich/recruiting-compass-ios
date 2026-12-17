import Foundation

enum OfferType: String, Codable, CaseIterable, Sendable {
  case fullRide = "full_ride"
  case partial
  case scholarship
  case recruitedWalkOn = "recruited_walk_on"
  case preferredWalkOn = "preferred_walk_on"
  case unknown

  /// Raw value safe to send to the server; nil for the decode-only `unknown` fallback so the key is omitted.
  var serverValue: String? { self == .unknown ? nil : rawValue }

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    let rawValue = try container.decode(String.self)
    self = OfferType(rawValue: rawValue) ?? .unknown
  }

  /// User-selectable values. Excludes `unknown`, a decode-only fallback.
  static var selectableCases: [OfferType] { allCases.filter { $0 != .unknown } }

  var displayName: String {
    switch self {
    case .fullRide: return String(localized: "Full ride")
    case .partial: return String(localized: "Partial")
    case .scholarship: return String(localized: "Scholarship")
    case .recruitedWalkOn: return String(localized: "Recruited walk-on")
    case .preferredWalkOn: return String(localized: "Preferred walk-on")
    case .unknown: return String(localized: "Unknown")
    }
  }
}
