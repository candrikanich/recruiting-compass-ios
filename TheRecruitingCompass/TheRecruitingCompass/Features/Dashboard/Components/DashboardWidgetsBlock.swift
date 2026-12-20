import SwiftUI

/// The Home widget stack plus its single unlock hint, wired to the dashboard view model. The dashboard and the Debug
/// gallery both render this, so the "show the hint when something is hidden for being empty" rule lives here only.
struct DashboardWidgetsBlock: View {
  @Bindable var viewModel: DashboardViewModel
  let refreshTriggers: DashboardRefreshTriggers
  var excludeWidthClasses: Set<WidgetWidth>?
  var onlyWidthClasses: Set<WidgetWidth>?
  /// A ready feed for the recent-activity widget; nil in the app, where the widget loads its own.
  var recentActivityFeed: ActivityFeedViewModel?

  /// One hint per screen: the iPad sidebar pass (`onlyWidthClasses`) leaves it to the main column.
  private var showsHint: Bool { onlyWidthClasses == nil && !viewModel.widgetsHiddenForEmpty.isEmpty }

  var body: some View {
    VStack(spacing: 16) {
      DashboardWidgetStack(
        order: viewModel.widgetVisibility.widgetOrder,
        visibility: viewModel.widgetVisibility.widgets,
        suggestions: viewModel.suggestions,
        pendingCount: viewModel.suggestionsPendingCount,
        familyUnitId: viewModel.currentFamilyUnitId,
        userId: viewModel.actingUserId,
        coachesNeedingFollowup: viewModel.coachesNeedingFollowup,
        allCoaches: viewModel.allCoaches,
        allSchools: viewModel.allSchools,
        coachFollowupTotal: viewModel.coachFollowupTotal,
        coachTotal: viewModel.coachTotal,
        events: viewModel.events,
        interactionTrends: viewModel.interactionTrends,
        interactionTrendsLastDate: viewModel.interactionTrendsLastDate,
        metrics: viewModel.metrics,
        schoolsWithOffersPercentage: viewModel.schoolsWithOffersPercentage,
        interactionsThisMonth: viewModel.interactionsThisMonth,
        daysUntilGraduationFormatted: viewModel.daysUntilGraduationFormatted,
        isEmpty: viewModel.isEmpty,
        athleteSport: viewModel.athleteSport,
        athleteGender: viewModel.athleteGender,
        graduationYear: viewModel.graduationYear,
        userDeadlines: viewModel.deadlines,
        quickTasks: $viewModel.quickTasks,
        onDismissSuggestion: { id in Task { await viewModel.dismissSuggestion(id) } },
        onCompleteSuggestion: { id in Task { await viewModel.completeSuggestion(id) } },
        onActionCompleted: { Task { await refreshTriggers.actionCompleted() } },
        onAddTask: viewModel.addTask,
        onToggleTask: viewModel.toggleTaskCompletion,
        onDeleteTask: viewModel.deleteTask,
        onClearCompleted: viewModel.clearCompletedTasks,
        onCoachContacted: { Task { await refreshTriggers.coachContacted() } },
        onEventCreated: { Task { await viewModel.fetchDashboardData() } },
        excludeWidthClasses: excludeWidthClasses,
        onlyWidthClasses: onlyWidthClasses,
        emptyWidgets: viewModel.widgetsHiddenForEmpty,
        onRecentActivityEmptyChange: { viewModel.setRecentActivityEmpty($0) },
        recentActivityFeed: recentActivityFeed
      )
      if showsHint {
        DashboardEmptyWidgetsHint()
      }
    }
  }
}
