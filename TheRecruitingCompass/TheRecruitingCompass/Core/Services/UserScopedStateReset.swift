import Foundation

/// What sign-out (or an account switch) drops so the next user never sees the last one's state.
/// Mirrors web's `resetAppState()`. Lives here, not in the app view, so a test can run it.
enum UserScopedStateReset {
  @MainActor
  static func run(
    familyManager: FamilyManager,
    nuxProgressManager: NuxProgressManager,
    onboardingManager: OnboardingManager,
    entitlementStore: EntitlementStore,
    recentSearches: RecentSearchesStore = .shared,
    dashboardCache: DashboardCache = .live
  ) {
    dashboardCache.purgeAll()
    familyManager.reset()
    recentSearches.clearAll()
    nuxProgressManager.reset()
    onboardingManager.reset()
    entitlementStore.reset()
    Task { await InMemoryCache.shared.removeAll() }
  }

  /// A launch that ends signed out (expired or unreadable session) never changes user, so `run` doesn't fire.
  static func sessionCheckFinished(isAuthenticated: Bool, dashboardCache: DashboardCache = .live) {
    if !isAuthenticated { dashboardCache.purgeAll() }
  }
}
