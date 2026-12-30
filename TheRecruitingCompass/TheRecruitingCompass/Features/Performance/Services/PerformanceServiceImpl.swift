import Foundation
import OSLog
import Supabase

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "PerformanceService"
)

/// Sendable: Stateless service with no mutable properties
final class PerformanceServiceImpl: PerformanceManaging, Sendable {
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager) {
    self.supabaseManager = supabaseManager
  }

  func fetchMetrics(userId: String) async throws -> [PerformanceMetric] {
    logger.debug("Fetching performance metrics for user \(userId)")
    do {
      let metrics: [PerformanceMetric] = try await supabaseManager.client
        .from("performance_metrics")
        .select()
        .eq("user_id", value: userId)
        .order("recorded_date", ascending: false)
        .execute()
        .value
      logger.info("Fetched \(metrics.count) performance metrics")
      return metrics
    } catch {
      logger.error("Failed to fetch metrics: \(error.localizedDescription)")
      throw error
    }
  }

  func createMetric(userId: String, familyUnitId: String?, request: MetricCreateRequest) async throws -> PerformanceMetric {
    logger.debug("Creating metric: \(request.metricType)")

    let payload = MetricInsertPayload(
      userId: userId,
      familyUnitId: FamilyUnitID.normalized(familyUnitId),
      metricType: request.metricType,
      value: request.value,
      unit: request.unit,
      recordedDate: request.recordedDate,
      verified: request.verified,
      notes: request.notes,
      source: request.source
    )

    let result: PerformanceMetric = try await supabaseManager.client
      .from("performance_metrics")
      .insert(payload)
      .select()
      .single()
      .execute()
      .value

    logger.info("Metric created: \(result.id)")
    return result
  }

  func updateMetric(id: String, request: MetricUpdateRequest) async throws -> PerformanceMetric {
    logger.debug("Updating metric: \(id)")

    let result: PerformanceMetric = try await supabaseManager.client
      .from("performance_metrics")
      .update(request)
      .eq("id", value: id)
      .select()
      .single()
      .execute()
      .value

    logger.info("Metric updated: \(id)")
    return result
  }

  func setPrimaryMetric(id: String) async throws {
    logger.debug("Setting primary metric: \(id)")
    struct SetPrimaryParams: Encodable { let pMetricId: String
      enum CodingKeys: String, CodingKey { case pMetricId = "p_metric_id" }
    }
    do {
      try await supabaseManager.client
        .rpc("set_primary_metric", params: SetPrimaryParams(pMetricId: id))
        .execute()
      // The function returns nothing, and an update an access rule hides changes no row without an error.
      struct Headline: Decodable { let isPrimary: Bool
        enum CodingKeys: String, CodingKey { case isPrimary = "is_primary" }
      }
      let rows: [Headline] = try await supabaseManager.client
        .from("performance_metrics")
        .select("is_primary")
        .eq("id", value: id)
        .execute()
        .value
      guard rows.first?.isPrimary == true else { throw NothingChangedError() }
      logger.info("Primary metric set: \(id)")
    } catch {
      logger.error("Failed to set primary metric: \(error.localizedDescription)")
      throw error
    }
  }

  func deleteMetric(id: String) async throws {
    logger.debug("Deleting metric: \(id)")
    try await supabaseManager.client
      .from("performance_metrics")
      .delete()
      .eq("id", value: id)
      .executeChangingRows()
    logger.info("Metric deleted: \(id)")
  }
}

struct MetricInsertPayload: Encodable {
  let userId: String
  let familyUnitId: String?
  let metricType: String
  let value: Double
  let unit: String
  let recordedDate: String
  let verified: Bool
  let notes: String?
  var source: String?

  enum CodingKeys: String, CodingKey {
    case userId = "user_id"
    case familyUnitId = "family_unit_id"
    case metricType = "metric_type"
    case value, unit
    case recordedDate = "recorded_date"
    case verified, notes, source
  }
}
