import Foundation

/// What sign-out (or an account switch) drops so the next user never sees the last one's state.
/// Mirrors web's `resetAppState()`. Lives here, not in the app view, so a test can run it.
enum UserScopedStateReset {
  /// `reset` runs only when the account really changed. A user saved by an older build can carry the same ID in
  /// uppercase, and that is not a new user.
  @MainActor
  static func userChanged(from previousId: String?, to id: String?, sharedItems: SharedItemsInbox? = nil, reset: () -> Void) {
    if let previousId, previousId.lowercased() != id?.lowercased() { reset() }
    (sharedItems ?? .shared).userChanged(to: id)
  }

  @MainActor
  static func run(
    familyManager: FamilyManager,
    nuxProgressManager: NuxProgressManager,
    onboardingManager: OnboardingManager,
    entitlementStore: EntitlementStore,
    recentSearches: RecentSearchesStore = .shared
  ) {
    familyManager.reset()
    recentSearches.clearAll()
    nuxProgressManager.reset()
    onboardingManager.reset()
    entitlementStore.reset()
    Task { await InMemoryCache.shared.removeAll() }
  }
}
