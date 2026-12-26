import Foundation

protocol EntitlementManaging: Sendable {
  /// Returns nil when the family has no subscription row (should not happen after the trigger, but tolerate it).
  func fetchSubscription(familyUnitId: String) async throws -> FamilySubscription?

  /// The server's own answer to whether this family may change anything.
  func fetchCanWrite(familyUnitId: String) async throws -> Bool

  /// Display-only server signal for the trial day count. Never gate writes on it.
  func fetchTrialCountdownVisible() async throws -> Bool
}
