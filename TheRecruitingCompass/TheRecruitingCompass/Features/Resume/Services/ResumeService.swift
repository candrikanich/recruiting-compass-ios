import Foundation
import Supabase

struct ResumeAccount: Decodable, Equatable, Sendable {
  var fullName: String?
  var email: String?
  var graduationYear: Int?

  enum CodingKeys: String, CodingKey {
    case email
    case fullName = "full_name"
    case graduationYear = "graduation_year"
  }
}

/// The parts of a resume no other service reads for a chosen athlete.
protocol ResumeManaging: Sendable {
  func fetchAccount(athleteId: String) async throws -> ResumeAccount?
  func fetchMetrics(athleteId: String) async throws -> [TemplateMetricRow]
}

struct ResumeServiceImpl: ResumeManaging {
  /// Everything `SourcedReadings` decides by. A column left out here reads as empty, not as an error.
  static let metricColumns = "metric_type, value, display_value, source, recorded_date, created_at, is_primary, verified"

  func fetchAccount(athleteId: String) async throws -> ResumeAccount? {
    let rows: [ResumeAccount] = try await SupabaseManager.shared.client
      .from("users").select("full_name, email, graduation_year")
      .eq("id", value: athleteId).limit(1).execute().value
    return rows.first
  }

  func fetchMetrics(athleteId: String) async throws -> [TemplateMetricRow] {
    try await SupabaseManager.shared.client
      .from("performance_metrics")
      .select(Self.metricColumns)
      .eq("user_id", value: athleteId)
      .order("recorded_date", ascending: false)
      .execute().value
  }
}
