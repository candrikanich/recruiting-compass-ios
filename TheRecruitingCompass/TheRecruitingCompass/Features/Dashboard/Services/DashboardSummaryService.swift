import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "DashboardSummary")

/// The dashboard body in one round trip (`dashboard_summary_v1`).
protocol DashboardSummaryFetching: Sendable {
  func fetchSummary(familyUnitId: String, timeZone: String) async throws -> DashboardSummary
}

final class DashboardSummaryServiceImpl: DashboardSummaryFetching, Sendable {
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager) {
    self.supabaseManager = supabaseManager
  }

  /// The contract's default `p_upcoming_limit` is 5; the old path loaded 10, so ask for 10 to show the same events.
  static func params(familyUnitId: String, timeZone: String) -> [String: AnyJSON] {
    [
      "p_family_unit_id": .string(familyUnitId),
      "p_tz": .string(timeZone),
      "p_upcoming_limit": .integer(10)
    ]
  }

  func fetchSummary(familyUnitId: String, timeZone: String) async throws -> DashboardSummary {
    try await logger.fetchOne("dashboard summary") {
      try await supabaseManager.client
        .rpc("dashboard_summary_v1", params: Self.params(familyUnitId: familyUnitId, timeZone: timeZone))
        .execute()
        .value
    }
  }
}
