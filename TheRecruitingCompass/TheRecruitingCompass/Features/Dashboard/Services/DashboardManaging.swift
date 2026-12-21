import Foundation

/// Service contract for aggregating the data displayed on the Dashboard home screen.
protocol DashboardManaging: Sendable {
  /// Returns high-level counts for the family unit. Schools, coaches and interactions are family-wide;
  /// `userId` (the target athlete) scopes offers and events, matching web.
  func fetchStats(familyUnitId: String, userId: String) async throws -> DashboardStats
  /// Returns all schools for the family unit (used to resolve school names in widgets).
  func fetchSchools(familyUnitId: String) async throws -> [School]
  /// Returns coaches associated with the given school IDs.
  func fetchCoaches(schoolIds: [String]) async throws -> [Coach]
  /// Returns recent interactions for the whole family (any member's), optionally capped at `limit`.
  func fetchInteractions(familyUnitId: String, limit: Int?) async throws -> [Interaction]
  /// Returns every family interaction at or after `since` (by `occurredAt`, or `createdAt` when it is nil).
  func fetchInteractions(familyUnitId: String, since: Date) async throws -> [Interaction]
  /// Returns the family's single newest interaction by `occurredAt` (rows without one sort last).
  func fetchLatestInteraction(familyUnitId: String) async throws -> Interaction?
  /// Family-wide coach and conversation counts plus the favorite school's name, for the first-run Home screen.
  /// Throws on any failed read so the caller can fail closed rather than treat an unknown count as zero or many.
  func fetchFirstRunSignals(familyUnitId: String) async throws -> FirstRunSignals
  /// Returns scholarship offers received by the user.
  func fetchOffers(userId: String) async throws -> [Offer]
  /// Returns the user's events soonest first, optionally only those starting on or after `startingOnOrAfter`
  /// (a local `yyyy-MM-dd` day, see `LocalDateString`) and capped at `limit`. The filter runs before the cap,
  /// so past events can't fill the limit.
  func fetchEvents(userId: String, startingOnOrAfter: String?, limit: Int?) async throws -> [FullEvent]
  /// Returns performance metrics logged by the user, optionally capped at `limit`.
  func fetchMetrics(userId: String, limit: Int?) async throws -> [PerformanceMetric]
  /// Fetches personalised action-item suggestions from the web API.
  /// - Parameters:
  ///   - location: The user's home location string, used for geo-relevant suggestions.
  ///   - accessToken: Bearer token for the web API; pass the Supabase session access token.
  func fetchSuggestions(location: String, athleteId: String?, accessToken: String?) async throws -> (suggestions: [Suggestion], pendingCount: Int)
  /// Releases the next few suggestions the server holds back, most urgent first.
  func releaseQueuedSuggestions(athleteId: String?, accessToken: String?) async throws
  /// Marks a suggestion as dismissed so it no longer appears in the Next up list.
  func dismissSuggestion(id: String, accessToken: String?) async throws
  /// Marks a suggestion as completed.
  func completeSuggestion(id: String, accessToken: String?) async throws
}
