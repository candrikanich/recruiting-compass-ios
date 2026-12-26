import Foundation

/// Recruiting phase (grade-year) derived from graduation year or milestone completion.
enum TimelinePhase: String, Codable, CaseIterable, Sendable {
  case freshman
  case sophomore
  case junior
  case senior
  case committed
  case unknown

  /// Raw value safe to send to the server; nil for the decode-only `unknown` fallback so the key is omitted.
  var serverValue: String? { self == .unknown ? nil : rawValue }

  init(from decoder: Decoder) throws {
    let rawValue = try decoder.singleValueContainer().decode(String.self)
    self = TimelinePhase(rawValue: rawValue) ?? .unknown
  }

  /// User-selectable values. Excludes `unknown`: a decode-only fallback for server values this build lacks.
  static var selectableCases: [TimelinePhase] {
    allCases.filter { $0 != .unknown }
  }

  /// Grade level (9–12) associated with this phase; nil for `unknown` so no section is treated as current.
  var gradeLevel: Int? {
    switch self {
    case .freshman: return 9
    case .sophomore: return 10
    case .junior: return 11
    case .senior, .committed: return 12
    case .unknown: return nil
    }
  }

  var displayLabel: String {
    switch self {
    case .freshman: return String(localized: "Freshman year")
    case .sophomore: return String(localized: "Sophomore year")
    case .junior: return String(localized: "Junior year")
    case .senior: return String(localized: "Senior year")
    case .committed: return String(localized: "After committing")
    case .unknown: return String(localized: "Unknown")
    }
  }

  /// For "<label> year" copy. The last stage is not a school year, so it has none.
  var yearLabel: String? { self == .committed ? nil : gradeLabel }

  /// Bare grade-year name (no "Year" suffix) — matches web's `getPhaseDisplayName`.
  var gradeLabel: String {
    switch self {
    case .freshman: return String(localized: "Freshman")
    case .sophomore: return String(localized: "Sophomore")
    case .junior: return String(localized: "Junior")
    case .senior: return String(localized: "Senior")
    case .committed: return String(localized: "After committing")
    case .unknown: return String(localized: "Unknown")
    }
  }

  var theme: String {
    switch self {
    case .freshman: return String(localized: "Foundation & awareness")
    case .sophomore: return String(localized: "Exposure & communication")
    case .junior: return String(localized: "Evaluation & relationship building")
    case .senior: return String(localized: "Commitment & transition")
    case .committed: return String(localized: "Post-commitment")
    case .unknown: return ""
    }
  }

  /// Map grade (9–12) to phase. Committed must be determined separately (NLI signed).
  static func from(gradeLevel: Int) -> TimelinePhase {
    switch gradeLevel {
    case 9: return .freshman
    case 10: return .sophomore
    case 11: return .junior
    case 12: return .senior
    default: return min(12, max(9, gradeLevel)) == 9 ? .freshman : .senior
    }
  }
}
