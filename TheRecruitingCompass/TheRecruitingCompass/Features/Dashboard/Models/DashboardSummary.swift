import Foundation

/// Wire shape of `dashboard_summary_v1` (contract 1, additive-only). Everything the contract may add later is
/// optional and unknown keys are ignored, so a newer server never breaks an older build. Timestamps stay strings:
/// the RPC returns whatever Postgres serialised, and `DashboardSummary+Body` parses them with the app's tolerant parsers.
struct DashboardSummary: Decodable, Equatable, Sendable {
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

  struct Counts: Decodable, Equatable, Sendable {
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

  struct EventRow: Decodable, Equatable, Sendable {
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

  struct SchoolRow: Decodable, Equatable, Sendable {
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
    let studentSize: Int?

    enum CodingKeys: String, CodingKey {
      case id, name, city, state, division, conference, status
      case statusChangedAt = "status_changed_at"
      case isFavorite = "is_favorite"
      case fitTier = "fit_tier"
      case faviconUrl = "favicon_url"
      case studentSize = "student_size"
    }
  }

  struct InteractionRow: Decodable, Equatable, Sendable {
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

  struct CoachFollowupSection: Decodable, Equatable, Sendable {
    let thresholdDays: Int?
    /// Every coach who needs follow-up, not just the `items` page.
    let total: Int?
    let items: [CoachRow]?

    enum CodingKeys: String, CodingKey {
      case thresholdDays = "threshold_days"
      case total, items
    }
  }

  struct CoachRow: Decodable, Equatable, Sendable {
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

  struct MetricRow: Decodable, Equatable, Sendable {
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
