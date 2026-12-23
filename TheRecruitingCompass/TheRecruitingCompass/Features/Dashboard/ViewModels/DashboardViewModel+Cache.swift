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
    isCacheEnabled() ? requestedCacheScope : nil
  }

  /// Whose entry a request is about. Not behind the switch: a refused copy is removed with the cache off too.
  var requestedCacheScope: DashboardCacheScope? {
    familyManager.dashboardCacheScope(userId: authManager.user?.id)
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

  /// True while the server refuses the family or athlete on screen; another one starts clean.
  var isAccessRefused: Bool {
    guard let accessRefusal else { return false }
    return accessRefusal.scope == requestedCacheScope
  }

  /// The newest load succeeded: it replaced the saved copy, and ends a refusal from an earlier load. Per-table reads
  /// must return one of the family's schools to count: row security answers a removed member with no rows, so there
  /// "it loaded" doesn't mean access is back.
  func noteFreshLoad(fromSummary: Bool) {
    cacheNote = nil
    guard let accessRefusal, !isCurrentFetch(accessRefusal.generation),
          fromSummary || (stats?.schoolCount ?? 0) > 0 else { return }
    self.accessRefusal = nil
  }

  /// The server refused this read, so neither the device nor the screen keeps what was saved for it. `scope` is the
  /// one captured when the request was sent: the athlete or account on screen may have changed since.
  func dropDashboardIfAccessDenied(_ error: Error, requestedFor scope: DashboardCacheScope?, generation: Int) {
    guard isAccessDenied(error) else { return }
    if let scope {
      dashboardCache.discard(.summary, scope: scope)
      dashboardCache.discard(.overview, scope: scope)
    }
    // A newer load owns the screen, unless the refused saved copy is still what it shows.
    guard isCurrentFetch(generation) || (cacheNote != nil && cacheNoteScope == scope) else { return }
    if let scope { accessRefusal = (scope, generation) }
    clearShownDashboard()
  }

  /// Everything the saved summary paints.
  private func clearShownDashboard() {
    cacheNote = nil
    lastUpdated = nil
    stats = nil
    events = []
    metrics = []
    interactionTrends = []
    interactionTrendsLastDate = nil
    coachesNeedingFollowup = []
    coachFollowupTotal = nil
    coachTotal = nil
    allCoaches = []
    allSchools = []
    for id in [DashboardWidgetID.upcomingEvents, .performance, .interactionTrends, .coachFollowup] {
      markWidget(id, .failed)
    }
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
