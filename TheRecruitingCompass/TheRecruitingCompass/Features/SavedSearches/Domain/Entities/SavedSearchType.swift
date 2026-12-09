import Foundation

/// `saved_searches.search_type`. Web writes all five; a value this build doesn't know (a newer web or a
/// future type) decodes to `.unknown` so one row never fails the whole list.
enum SavedSearchType: Sendable, Equatable, Hashable, Codable {
  case all, schools, coaches, interactions, metrics
  case unknown(String)

  init(rawValue: String) {
    switch rawValue {
    case "all": self = .all
    case "schools": self = .schools
    case "coaches": self = .coaches
    case "interactions": self = .interactions
    case "metrics": self = .metrics
    default: self = .unknown(rawValue)
    }
  }

  var rawValue: String {
    switch self {
    case .all: "all"
    case .schools: "schools"
    case .coaches: "coaches"
    case .interactions: "interactions"
    case .metrics: "metrics"
    case .unknown(let raw): raw
    }
  }

  /// iOS has Schools and Coaches lists only; interactions, metrics and unknown types stay out of its UI.
  var isSupportedOnIOS: Bool {
    switch self {
    case .all, .schools, .coaches: true
    case .interactions, .metrics, .unknown: false
    }
  }

  init(from decoder: Decoder) throws {
    self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(rawValue)
  }
}
