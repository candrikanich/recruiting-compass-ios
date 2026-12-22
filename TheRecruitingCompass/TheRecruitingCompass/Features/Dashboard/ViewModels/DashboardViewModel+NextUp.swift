import Foundation

extension DashboardViewModel {
  /// Home's Next up list, from every source that feeds it.
  func nextUpContent(
    timeline: TimelineViewModel, progress: NuxProgressManager, isParent: Bool, athleteFullName: String?
  ) -> NextUpContent {
    NextUpContent(.init(
      suggestions: widgetVisibility.widgets.actionItems ? suggestions : [],
      suggestionsLoad: suggestionsLoad,
      tasks: timeline.nextSteps,
      tasksLoad: timeline.nextStepsLoad,
      progress: progress.progress,
      isProgressLoaded: progress.isLoaded,
      progressFailed: progress.didLoadFail,
      unreadableSteps: unreadableSetupSteps,
      schoolCount: stats?.schoolCount,
      coachCount: stats?.coachCount,
      countsFailed: statsLoadFailed,
      isParent: isParent,
      athleteFullName: athleteFullName
    ))
  }

  /// "Try again": reads again only what `content` says couldn't be read.
  func retryNextUp(
    _ content: NextUpContent, progress: NuxProgressManager, userId: String?,
    reloadTimeline: () async -> Void
  ) async {
    // Decided before anything reloads and clears the failures.
    let reloadsDashboard = content.hasSetupFailure && (statsLoadFailed || !unreadableSetupSteps.isEmpty)
    let progressFailed = progress.didLoadFail
    // A full reload reads the action items itself.
    async let list: Void = retryActionItems(content.hasListFailure && !reloadsDashboard)
    async let setup: Void = retrySetup(
      userId: content.hasSetupFailure && progressFailed ? userId : nil, progress: progress,
      reloadsDashboard: reloadsDashboard)
    if content.hasListFailure { await reloadTimeline() }
    _ = await (list, setup)
  }

  private func retryActionItems(_ needed: Bool) async {
    if needed { await fetchSuggestions() }
  }

  private func retrySetup(userId: String?, progress: NuxProgressManager, reloadsDashboard: Bool) async {
    if let userId { await progress.load(userId: userId) }
    if reloadsDashboard { await fetchDashboardData() }
  }
}
