import Foundation

enum LetterStatus: String, Decodable, Sendable, CaseIterable, Identifiable {
  case notRequested = "not_requested"
  case requested
  case received
  case submitted
  case unknown

  /// Raw value safe to send to the server; nil for the decode-only `unknown` fallback so the key is omitted.
  var serverValue: String? { self == .unknown ? nil : rawValue }

  init(from decoder: Decoder) throws {
    let rawValue = try decoder.singleValueContainer().decode(String.self)
    self = LetterStatus(rawValue: rawValue) ?? .unknown
  }

  /// User-selectable values. Excludes `unknown`: a decode-only fallback for server values this build lacks.
  static var selectableCases: [LetterStatus] { allCases.filter { $0 != .unknown } }

  var id: String { rawValue }

  /// The family doesn't have the letter yet.
  var isAwaited: Bool { self == .notRequested || self == .requested }

  var displayName: String {
    switch self {
    case .notRequested: return String(localized: "Not requested")
    case .requested: return String(localized: "Requested")
    case .received: return String(localized: "Received")
    case .submitted: return String(localized: "Submitted")
    case .unknown: return String(localized: "Unknown")
    }
  }

  var badgeColor: BadgeColor {
    switch self {
    case .requested: return .blue
    case .received: return .emerald
    case .submitted: return .purple
    case .notRequested, .unknown: return .slate
    }
  }
}

enum LetterDeadline: String, CaseIterable, Identifiable, Sendable {
  case overdue, dueSoon, ok

  var id: String { rawValue }

  var displayName: String {
    switch self {
    case .overdue: return String(localized: "Overdue")
    case .dueSoon: return String(localized: "Due soon")
    case .ok: return String(localized: "OK")
    }
  }
}
