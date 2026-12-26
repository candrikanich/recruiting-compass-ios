import Foundation
@testable import TheRecruitingCompass

final class MockDashboardSummaryService: DashboardSummaryFetching, @unchecked Sendable {
  private(set) var callCount = 0
  private(set) var lastFamilyUnitId: String?
  private(set) var lastTimeZone: String?
  var result: Result<DashboardSummary, Error> = .success(DashboardSummaryFixtures.full)

  /// Awaited inside the request, so a test can act while it is in flight.
  var gate: (@MainActor @Sendable () async -> Void)?

  func fetchSummary(familyUnitId: String, timeZone: String) async throws -> DashboardSummary {
    await gate?()
    callCount += 1
    lastFamilyUnitId = familyUnitId
    lastTimeZone = timeZone
    return try result.get()
  }
}

enum DashboardSummaryFixtures {
  /// Mirrors the jsonb `dashboard_summary_v1` builds (web supabase/migrations/20261218120000_dashboard_summary_v1.sql),
  /// plus one key the contract does not have yet.
  static let fullJSON = """
  {
    "contract": 1,
    "generated_at": "2026-12-18T15:30:00.123456+00:00",
    "family_unit_id": "family-1",
    "athlete_id": "athlete-1",
    "timezone": "America/Chicago",
    "counts": {
      "schools": 2, "coaches": 7, "interactions": 40, "interactions_this_month": 6,
      "events_total": 9, "events_upcoming": 3, "offers_total": 4, "offers_accepted": 1,
      "schools_with_offers": 2, "video_links": 1, "added_in_contract_two": 99
    },
    "last_contact_at": "2026-12-17T20:00:00+00:00",
    "upcoming_events": [
      {"id": "e1", "name": "Showcase", "type": "showcase", "start_date": "2026-12-20", "end_date": null,
       "location": "Dallas", "school_id": "s1", "registered": true}
    ],
    "schools": [
      {"id": "s1", "name": "Alpha U", "city": "Austin", "state": "TX", "division": "D1", "conference": "Big",
       "status": "interested", "status_changed_at": "2026-12-01T00:00:00+00:00", "is_favorite": true,
       "fit_tier": "reach", "favicon_url": null, "student_size": 20000},
      {"id": "s2", "name": "Beta College", "city": null, "state": null, "division": null, "conference": null,
       "status": "researching", "status_changed_at": null, "is_favorite": false, "fit_tier": null,
       "favicon_url": null, "student_size": null}
    ],
    "interactions_30d": [
      {"id": "i1", "school_id": "s1", "type": "email", "direction": "outbound",
       "occurred_at": "2026-12-17T20:00:00+00:00", "created_at": "2026-12-17T20:01:00+00:00"},
      {"id": "i2", "school_id": null, "type": "text", "direction": "inbound",
       "occurred_at": null, "created_at": "2026-12-10T12:00:00+00:00"}
    ],
    "coach_followup": {
      "threshold_days": 14, "total": 6,
      "items": [
        {"id": "c1", "first_name": "Pat", "last_name": "Lee", "role": "head", "school_id": "s1",
         "email": "pat@example.com", "phone": null, "last_contact_date": null}
      ]
    },
    "metrics_recent": [
      {"id": "m1", "metric_type": "velocity", "value": 82.5, "unit": "mph", "recorded_date": "2026-12-15",
       "verified": false}
    ],
    "prefs": {"dashboard": null, "player": {"graduation_year": 2028}, "location": null}
  }
  """

  static var full: DashboardSummary { decode(fullJSON) }

  /// A parent whose family has no player yet: no athlete, nothing recorded.
  static let noPlayerJSON = """
  {
    "contract": 1, "generated_at": "2026-12-18T15:30:00+00:00", "family_unit_id": "family-1",
    "athlete_id": null, "timezone": "UTC",
    "counts": {"schools": 0, "coaches": 0, "interactions": 0, "interactions_this_month": 0, "events_total": 0,
               "events_upcoming": 0, "offers_total": 0, "offers_accepted": 0, "schools_with_offers": 0,
               "video_links": 0},
    "last_contact_at": null, "upcoming_events": [], "schools": [], "interactions_30d": [],
    "coach_followup": {"threshold_days": 14, "total": 0, "items": []},
    "metrics_recent": [], "prefs": {"dashboard": null, "player": null, "location": null}
  }
  """

  static func decode(_ json: String) -> DashboardSummary {
    // swiftlint:disable:next force_try
    try! JSONDecoder().decode(DashboardSummary.self, from: Data(json.utf8))
  }
}
