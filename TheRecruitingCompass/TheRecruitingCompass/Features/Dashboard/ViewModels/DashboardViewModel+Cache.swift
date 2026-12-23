import Foundation

/// Stale-while-revalidate: the last summary paints at once, the usual load then replaces it.
extension DashboardViewModel {
  /// Read on every load, so a switch flipped by the next flag refresh takes effect.
  func useFeatureFlags(_ flags: FeatureFlagStore?) {
    isSummaryRPCEnabled = { flags.isEnabled(.dashboardSummaryRPC) }
    isCacheEnabled = { flags.isEnabled(.dashboardCache) }
  }

  /// Whose entry may be read or written right now; nil with the switch off or before a family is loaded. Asked again
  /// when a response lands, so an account or athlete that changed meanwhile gets nothing stored.
  var cacheScope: DashboardCacheScope? {
    guard isCacheEnabled() else { return nil }
    return familyManager.dashboardCacheScope(userId: authManager.user?.id)
  }

  /// Puts the saved summary on screen, unless this athlete's dashboard is already there.
  func restoreCachedSummary(isAlreadyShown: Bool) {
    // The summary switch too: a cache of a contract that was just turned off must not render.
    guard isSummaryRPCEnabled(), let scope = cacheScope else {
      cacheNote = nil
      return
    }
    if cacheNoteScope != scope { cacheNote = nil }
    dashboardCache.retain(userId: scope.userId, familyUnitIds: familyManager.membershipFamilyIds)
    guard !isAlreadyShown, cacheNote == nil,
          let entry = dashboardCache.load(DashboardSummary.self, .summary, scope: scope)
    else { return }
    guard entry.value.isCacheable(familyUnitId: scope.familyUnitId) else {
      dashboardCache.discard(.summary, scope: scope)
      return
    }
    showCached(entry.value.body(familyUnitId: scope.familyUnitId), savedAt: entry.savedAt, scope: scope)
  }

  func showCached(_ body: DashboardBody, savedAt: Date, scope: DashboardCacheScope) {
    stats = body.stats
    statsLoadFailed = false
    applyBody(body)
    lastUpdated = savedAt
    cacheNoteScope = scope
    cacheNote = DashboardCacheNote(savedAt: savedAt)
    announceCacheNote()
  }

  /// A load that succeeded replaced the saved copy.
  func clearCacheNote() {
    cacheNote = nil
  }

  /// True when the saved dashboard is on screen and stays there: the caller then shows no error of its own.
  func keepCachedDashboardAfterFailure() -> Bool {
    guard cacheNote != nil else { return false }
    let announced = cacheNote?.refreshFailed == true
    cacheNote?.refreshFailed = true
    if !announced { announceCacheNote() }
    return true
  }

  func storeSummary(_ summary: DashboardSummary, requestedFor scope: DashboardCacheScope?) {
    guard let scope, scope == cacheScope,
          summary.isCacheable(familyUnitId: scope.familyUnitId) else { return }
    dashboardCache.save(summary, .summary, scope: scope, savedAt: currentDate)
  }

  private func announceCacheNote() {
    guard let cacheNote else { return }
    announcer.announce(cacheNote.text(now: currentDate))
  }
}
