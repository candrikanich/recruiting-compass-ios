import Foundation

/// The `saved_searches.filters` jsonb, as web writes it (`domain/search/filters.ts`): `{"v": 1, "schools": {...},
/// "coaches": {...}}`. iOS reads only the groups it has lists for and ignores every other key, including
/// `interactions`, `metrics` and any newer `"v"`. Each field decodes on its own, so a value of an unexpected
/// type drops that field, never the row.
struct SavedSearchFilters: Sendable, Equatable, Codable {
  static let currentVersion = 1

  struct Schools: Sendable, Equatable, Codable {
    var division: String?
    var state: String?
    var verified: Bool?

    init(division: String? = nil, state: String? = nil, verified: Bool? = nil) {
      self.division = division
      self.state = state
      self.verified = verified
    }

    private enum CodingKeys: String, CodingKey { case division, state, verified }

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      division = Self.nonBlank(try? container.decodeIfPresent(String.self, forKey: .division))
      state = Self.nonBlank(try? container.decodeIfPresent(String.self, forKey: .state))
      verified = try? container.decodeIfPresent(Bool.self, forKey: .verified)
    }

    /// Web stores "no choice" as `""` and `null`; always written back in that shape so web's own default
    /// filters line up (all three keys present).
    func encode(to encoder: Encoder) throws {
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encode(division ?? "", forKey: .division)
      try container.encode(state ?? "", forKey: .state)
      if let verified {
        try container.encode(verified, forKey: .verified)
      } else {
        try container.encodeNil(forKey: .verified)
      }
    }

    private static func nonBlank(_ value: String?) -> String? {
      guard let value, !value.isEmpty else { return nil }
      return value
    }
  }

  /// Web's coach filter group is `{}` today (the coaches table has nothing to filter on); the group is kept
  /// so a saved search keeps its shape.
  struct Coaches: Sendable, Equatable, Codable {
    init() {}
    init(from decoder: Decoder) throws {
      _ = try decoder.container(keyedBy: EmptyKeys.self)
    }
    func encode(to encoder: Encoder) throws {
      _ = encoder.container(keyedBy: EmptyKeys.self)
    }
    private enum EmptyKeys: CodingKey {}
  }

  var version: Int
  var schools: Schools?
  var coaches: Coaches?

  init(schools: Schools? = nil, coaches: Coaches? = nil, version: Int = SavedSearchFilters.currentVersion) {
    self.version = version
    self.schools = schools
    self.coaches = coaches
  }

  private enum CodingKeys: String, CodingKey {
    case version = "v"
    case schools, coaches
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    version = (try? container.decodeIfPresent(Int.self, forKey: .version)) ?? Self.currentVersion
    schools = try? container.decodeIfPresent(Schools.self, forKey: .schools)
    coaches = try? container.decodeIfPresent(Coaches.self, forKey: .coaches)
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(Self.currentVersion, forKey: .version)
    try container.encodeIfPresent(schools, forKey: .schools)
    try container.encodeIfPresent(coaches, forKey: .coaches)
  }
}
