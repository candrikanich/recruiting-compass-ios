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

  func fetchSummary(familyUnitId: String, timeZone: String) async throws -> DashboardSummary {
    try await logger.fetchOne("dashboard summary") {
      try await supabaseManager.client
        .rpc("dashboard_summary_v1", params: [
          "p_family_unit_id": AnyJSON.string(familyUnitId),
          "p_tz": AnyJSON.string(timeZone)
        ])
        .execute()
        .value
    }
  }
}
