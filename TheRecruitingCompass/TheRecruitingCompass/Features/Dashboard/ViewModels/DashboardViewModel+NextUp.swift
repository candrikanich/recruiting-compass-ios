import Foundation

extension DashboardViewModel {
  func setupEvidence(progress: NuxProgressManager, familyMemberCount: Int) -> SetupEvidence {
    SetupEvidence(
      isProgressLoaded: progress.isLoaded,
      progressFailed: progress.didLoadFail,
      completeness: settledProfileCompleteness,
      hasSchool: (stats?.schoolCount ?? 0) > 0,
      hasCoach: (stats?.coachCount ?? 0) > 0,
      hasSport: athleteSport != nil,
      hasAcademics: playerDetails?.gpa != nil || playerDetails?.satScore != nil || playerDetails?.actScore != nil,
      hasFamily: familyMemberCount > 1
    )
  }

  /// Home's Next up list, from every source that feeds it.
  func nextUpContent(
    timeline: TimelineViewModel, progress: NuxProgressManager, readiness: ReadinessNextUpViewModel? = nil,
    isParent: Bool, athleteFullName: String?
  ) -> NextUpContent {
    NextUpContent(.init(
      suggestions: widgetVisibility.widgets.actionItems ? suggestions : [],
      suggestionsLoad: suggestionsLoad,
      tasks: timeline.nextSteps,
      tasksLoad: timeline.nextStepsLoad,
      readiness: readiness?.items(for: nextUpOwnerId) ?? [],
      isReadinessChecked: readiness?.isChecked(for: nextUpOwnerId) ?? true,
      progress: progress.progress,
      isProgressLoaded: progress.isLoaded,
      progressFailed: progress.didLoadFail,
      unreadableSteps: unreadableSetupSteps,
      schoolCount: stats?.schoolCount,
      coachCount: stats?.coachCount,
      countsFailed: statsLoadFailed,
      coachSchool: timeline.coachSchool,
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
    let reloadsDashboard = content.hasSetupFailure && (statsLoadFailed || isProfileUnreadable)
    let reloadsFamily = content.hasSetupFailure && isFamilyUnreadable
    let progressFailed = progress.didLoadFail
    // A full reload reads the action items itself.
    async let list: Void = retryActionItems(content.hasListFailure && !reloadsDashboard)
    async let setup: Void = retrySetup(
      userId: content.hasSetupFailure && progressFailed ? userId : nil, progress: progress,
      reloadsFamily: reloadsFamily, reloadsDashboard: reloadsDashboard)
    if content.hasListFailure { await reloadTimeline() }
    _ = await (list, setup)
  }

  private func retryActionItems(_ needed: Bool) async {
    if needed { await fetchSuggestions() }
  }

  private func retrySetup(
    userId: String?, progress: NuxProgressManager, reloadsFamily: Bool, reloadsDashboard: Bool
  ) async {
    if let userId { await progress.load(userId: userId) }
    // Before the dashboard: a fresh family read can move the selected athlete.
    if reloadsFamily { await reloadFamily() }
    if reloadsDashboard { await fetchDashboardData() }
  }
}
