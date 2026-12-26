import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "DashboardSummary")

extension DashboardViewModel {
  /// The summary request for one load, started alongside everything else. Resolves to nil when it failed, so
  /// each consumer falls back to its per-table read without a second source of truth.
  typealias SummaryLoad = Task<DashboardBody?, Never>

  /// nil when the kill switch is off: the load is exactly the per-table path.
  func startSummaryLoad(
    familyUnitId: String, requestScope: DashboardCacheScope?, generation: Int
  ) -> SummaryLoad? {
    guard isSummaryRPCEnabled() else { return nil }
    let service = summaryService
    let timeZone = TimeZone.current.identifier
    let scope = cacheScope
    return Task {
      do {
        let summary = try await service.fetchSummary(familyUnitId: familyUnitId, timeZone: timeZone)
        storeSummary(summary, requestedFor: scope)
        return summary.body(familyUnitId: familyUnitId, now: Date.now)
      } catch {
        // The per-table reads that follow are the authority on what is still visible.
        dropDashboardIfAccessDenied(error, requestedFor: requestScope, generation: generation)
        // A superseded load cancels its request; that is not an outage.
        if !ViewModelHelpers.isCancellation(error) { reportSummaryFailure(error) }
        return nil
      }
    }
  }

  /// The summary result if this load is still the current one; nil sends the caller to its per-table read.
  func summaryBody(_ summary: SummaryLoad?, generation: Int) async -> DashboardBody? {
    guard let summary else { return nil }
    let body = await withTaskCancellationHandler { await summary.value } onCancel: { summary.cancel() }
    guard !Task.isCancelled, isCurrentFetch(generation) else { return nil }
    return body
  }

  /// Events, metrics, interaction trends and coach follow-up: from the summary when it loaded, otherwise the
  /// four per-table reads (which are also today's path with the switch off).
  func loadBodyWidgets(familyUnitId: String?, summary: SummaryLoad?) async {
    let widgets = widgetVisibility.widgets
    if let familyUnitId, let summary {
      let body = await withTaskCancellationHandler(operation: { await summary.value }, onCancel: { summary.cancel() })
      guard !Task.isCancelled else { return }
      if let body {
        applyBody(body)
        return
      }
    }
    async let eventsTask: Void = fetchEventsIfNeeded(widgets.eventsSummary)
    async let metricsTask: Void = fetchMetricsIfNeeded(widgets.performanceSummary)
    async let trendsTask: Void = fetchTrendsIfNeeded(widgets.interactionTrendChart)
    async let coachesTask: Void = fetchCoachesFollowupIfNeeded(widgets.coachFollowupWidget && familyUnitId != nil)
    _ = await (eventsTask, metricsTask, trendsTask, coachesTask)
  }

  static func names(of schools: [School]) -> [String: String] {
    Dictionary(schools.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
  }

  /// Hidden widgets get the same empty state the per-table path gives them.
  func applyBody(_ body: DashboardBody) {
    for id in [DashboardWidgetID.upcomingEvents, .performance, .interactionTrends, .coachFollowup] {
      widgetLoads[id] = widgetVisibility.widgets[keyPath: id.visibilityKeyPath] ? .loaded : nil
    }
    schoolNames = Self.names(of: body.schools)
    let widgets = widgetVisibility.widgets
    events = widgets.eventsSummary ? body.events : []
    metrics = widgets.performanceSummary ? body.metrics : []
    if widgets.interactionTrendChart {
      interactionTrends = body.interactionTrends
      interactionTrendsLastDate = body.interactionTrendsLastDate
    } else {
      interactionTrends = []
      interactionTrendsLastDate = nil
    }
    if widgets.coachFollowupWidget {
      coachesNeedingFollowup = body.coachesNeedingFollowup
      coachFollowupTotal = body.followupTotal
      coachTotal = body.coachTotal
      allCoaches = []
      allSchools = body.schools
    } else {
      coachesNeedingFollowup = []
      coachFollowupTotal = nil
      coachTotal = nil
      allCoaches = []
      allSchools = []
    }
  }

  private func reportSummaryFailure(_ error: Error) {
    logger.warning("dashboard_summary_v1 failed, using per-table reads: \(String(describing: type(of: error)))")
    guard !hasReportedSummaryFailure else { return }
    hasReportedSummaryFailure = true
    summaryErrorReporter(error)
  }
}
