import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "DashboardService")

extension DashboardServiceImpl {
  func fetchFirstRunSignals(familyUnitId: String) async throws -> FirstRunSignals {
    async let coaches = exactCount(table: "coaches", column: "family_unit_id", value: familyUnitId)
    async let conversations = exactCount(table: "interactions", column: "family_unit_id", value: familyUnitId)
    async let topSchools = fetchTopSchools(familyUnitId: familyUnitId)
    return try await FirstRunSignals(
      coachCount: coaches,
      conversationCount: conversations,
      favoriteSchoolName: topSchools.first { $0.isFavorite == true }?.name,
      coachSchool: FirstCoachSchool.pick(from: topSchools)
    )
  }

  /// Favorites first. Two rows are enough to tell the only school from one of several.
  private func fetchTopSchools(familyUnitId: String) async throws -> [FirstCoachSchool.Candidate] {
    try await logger.fetch("top schools") {
      try await supabaseManager.client
        .from("schools")
        .select("id,name,is_favorite")
        .eq("family_unit_id", value: familyUnitId)
        .order("is_favorite", ascending: false, nullsFirst: false)
        .order("name", ascending: true)
        .limit(2)
        .execute()
        .value
    }
  }
}
