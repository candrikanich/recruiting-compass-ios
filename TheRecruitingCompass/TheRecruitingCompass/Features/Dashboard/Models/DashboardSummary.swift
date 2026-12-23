import Foundation

/// Wire shape of `dashboard_summary_v1` (contract 1, additive-only). Everything the contract may add later is
/// optional and unknown keys are ignored, so a newer server never breaks an older build. Timestamps stay strings:
/// the RPC returns whatever Postgres serialised, and `DashboardSummary+Body` parses them with the app's tolerant parsers.
struct DashboardSummary: Codable, Equatable, Sendable {
  /// The contract version this build was written against; anything else is shown but never cached.
  static let supportedContract = 1

  func isCacheable(familyUnitId: String) -> Bool {
    contract == Self.supportedContract && self.familyUnitId == familyUnitId
  }

  let contract: Int?
  let generatedAt: String?
  let familyUnitId: String?
  /// Null when the family has no player yet (a parent who has not added one).
  let athleteId: String?
  let timezone: String?
  let counts: Counts?
  let lastContactAt: String?
  let upcomingEvents: [EventRow]?
  let schools: [SchoolRow]?
  let interactions30d: [InteractionRow]?
  let coachFollowup: CoachFollowupSection?
  let metricsRecent: [MetricRow]?

  /// Row sections decode one row at a time: a malformed row is dropped, never the whole summary.
  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    contract = try container.decodeIfPresent(Int.self, forKey: .contract)
    generatedAt = try container.decodeIfPresent(String.self, forKey: .generatedAt)
    familyUnitId = try container.decodeIfPresent(String.self, forKey: .familyUnitId)
    athleteId = try container.decodeIfPresent(String.self, forKey: .athleteId)
    timezone = try container.decodeIfPresent(String.self, forKey: .timezone)
    counts = try container.decodeIfPresent(Counts.self, forKey: .counts)
    lastContactAt = try container.decodeIfPresent(String.self, forKey: .lastContactAt)
    upcomingEvents = try container.decodeRows(EventRow.self, forKey: .upcomingEvents)
    schools = try container.decodeRows(SchoolRow.self, forKey: .schools)
    interactions30d = try container.decodeRows(InteractionRow.self, forKey: .interactions30d)
    coachFollowup = try container.decodeIfPresent(CoachFollowupSection.self, forKey: .coachFollowup)
    metricsRecent = try container.decodeRows(MetricRow.self, forKey: .metricsRecent)
  }

  enum CodingKeys: String, CodingKey {
    case contract
    case generatedAt = "generated_at"
    case familyUnitId = "family_unit_id"
    case athleteId = "athlete_id"
    case timezone, counts
    case lastContactAt = "last_contact_at"
    case upcomingEvents = "upcoming_events"
    case schools
    case interactions30d = "interactions_30d"
    case coachFollowup = "coach_followup"
    case metricsRecent = "metrics_recent"
  }

  struct Counts: Codable, Equatable, Sendable {
    let schools: Int?
    let coaches: Int?
    let interactions: Int?
    let interactionsThisMonth: Int?
    let eventsTotal: Int?
    let eventsUpcoming: Int?
    let offersTotal: Int?
    let offersAccepted: Int?
    let schoolsWithOffers: Int?
    let videoLinks: Int?

    enum CodingKeys: String, CodingKey {
      case schools, coaches, interactions
      case interactionsThisMonth = "interactions_this_month"
      case eventsTotal = "events_total"
      case eventsUpcoming = "events_upcoming"
      case offersTotal = "offers_total"
      case offersAccepted = "offers_accepted"
      case schoolsWithOffers = "schools_with_offers"
      case videoLinks = "video_links"
    }
  }

  struct EventRow: Codable, Equatable, Sendable {
    let id: String
    let name: String?
    let type: String?
    let startDate: String?
    let endDate: String?
    let location: String?
    let schoolId: String?
    let registered: Bool?

    enum CodingKeys: String, CodingKey {
      case id, name, type, location, registered
      case startDate = "start_date"
      case endDate = "end_date"
      case schoolId = "school_id"
    }
  }

  struct SchoolRow: Codable, Equatable, Sendable {
    let id: String
    let name: String?
    let city: String?
    let state: String?
    let division: String?
    let conference: String?
    let status: String?
    let statusChangedAt: String?
    let isFavorite: Bool?
    let fitTier: String?
    let faviconUrl: String?
    /// `academic_info` is free-form jsonb, so a number may arrive as a string; unreadable becomes nil.
    let studentSize: Int?
    let latitude: Double?
    let longitude: Double?

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      id = try container.decode(String.self, forKey: .id)
      name = try container.decodeIfPresent(String.self, forKey: .name)
      city = try container.decodeIfPresent(String.self, forKey: .city)
      state = try container.decodeIfPresent(String.self, forKey: .state)
      division = try container.decodeIfPresent(String.self, forKey: .division)
      conference = try container.decodeIfPresent(String.self, forKey: .conference)
      status = try container.decodeIfPresent(String.self, forKey: .status)
      statusChangedAt = try container.decodeIfPresent(String.self, forKey: .statusChangedAt)
      isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite)
      fitTier = try container.decodeIfPresent(String.self, forKey: .fitTier)
      faviconUrl = try container.decodeIfPresent(String.self, forKey: .faviconUrl)
      studentSize = container.lenientNumber(forKey: .studentSize).map { Int($0) }
      latitude = container.lenientNumber(forKey: .latitude)
      longitude = container.lenientNumber(forKey: .longitude)
    }

    enum CodingKeys: String, CodingKey {
      case id, name, city, state, division, conference, status, latitude, longitude
      case statusChangedAt = "status_changed_at"
      case isFavorite = "is_favorite"
      case fitTier = "fit_tier"
      case faviconUrl = "favicon_url"
      case studentSize = "student_size"
    }
  }

  struct InteractionRow: Codable, Equatable, Sendable {
    let id: String
    let schoolId: String?
    let type: String?
    let direction: String?
    let occurredAt: String?
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
      case id, type, direction
      case schoolId = "school_id"
      case occurredAt = "occurred_at"
      case createdAt = "created_at"
    }
  }

  struct CoachFollowupSection: Codable, Equatable, Sendable {
    let thresholdDays: Int?
    /// Every coach who needs follow-up, not just the `items` page.
    let total: Int?
    let items: [CoachRow]?

    init(from decoder: Decoder) throws {
      let container = try decoder.container(keyedBy: CodingKeys.self)
      thresholdDays = try container.decodeIfPresent(Int.self, forKey: .thresholdDays)
      total = try container.decodeIfPresent(Int.self, forKey: .total)
      items = try container.decodeRows(CoachRow.self, forKey: .items)
    }

    enum CodingKeys: String, CodingKey {
      case thresholdDays = "threshold_days"
      case total, items
    }
  }

  struct CoachRow: Codable, Equatable, Sendable {
    let id: String
    let firstName: String?
    let lastName: String?
    let role: String?
    let schoolId: String?
    let email: String?
    let phone: String?
    let lastContactDate: String?

    enum CodingKeys: String, CodingKey {
      case id, role, email, phone
      case firstName = "first_name"
      case lastName = "last_name"
      case schoolId = "school_id"
      case lastContactDate = "last_contact_date"
    }
  }

  struct MetricRow: Codable, Equatable, Sendable {
    let id: String
    let metricType: String?
    let value: Double?
    let unit: String?
    let recordedDate: String?
    let verified: Bool?

    enum CodingKeys: String, CodingKey {
      case id, value, unit, verified
      case metricType = "metric_type"
      case recordedDate = "recorded_date"
    }
  }
}

private struct DiscardedRow: Decodable {}

fileprivate extension KeyedDecodingContainer {
  /// nil when absent or null; otherwise every row that decodes. A failed element doesn't advance the container,
  /// so it is consumed as an empty struct to move past it.
  func decodeRows<Row: Decodable>(_ type: Row.Type, forKey key: Key) throws -> [Row]? {
    guard contains(key), try !decodeNil(forKey: key) else { return nil }
    var rows = try nestedUnkeyedContainer(forKey: key)
    var decoded: [Row] = []
    while !rows.isAtEnd {
      if let row = try? rows.decode(Row.self) {
        decoded.append(row)
      } else {
        _ = try? rows.decode(DiscardedRow.self)
      }
    }
    return decoded
  }

  /// A number, or a string holding one; anything else is nil rather than a decode failure.
  func lenientNumber(forKey key: Key) -> Double? {
    if let number = try? decodeIfPresent(Double.self, forKey: key) { return number }
    guard let text = try? decodeIfPresent(String.self, forKey: key) else { return nil }
    return Double(text.trimmingCharacters(in: .whitespaces))
  }
}
