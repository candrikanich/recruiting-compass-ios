import Foundation
import Supabase

/// Persists the account-level "Share usage analytics" setting (`users.analytics_opt_out`, web#1838).
protocol AnalyticsConsentManaging: Sendable {
  func setOptOut(_ optOut: Bool, userId: String) async throws
}

struct AnalyticsConsentService: AnalyticsConsentManaging {
  func setOptOut(_ optOut: Bool, userId: String) async throws {
    try await SupabaseManager.shared.client
      .from("users")
      .update(["analytics_opt_out": optOut])
      .eq("id", value: userId)
      .execute()
  }
}
