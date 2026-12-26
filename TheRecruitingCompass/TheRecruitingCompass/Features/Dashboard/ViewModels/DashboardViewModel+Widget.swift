import Foundation

/// `loadedAt` makes an unchanged list count as fresh again after each load.
struct NextUpWidgetPublication: Equatable {
  let update: NextUpWidgetUpdate
  let loadedAt: Date?
}

extension DashboardViewModel {
  func widgetPublication(
    content: NextUpContent, timeline: TimelineViewModel, isShown: Bool, isParent: Bool, athleteFullName: String?
  ) -> NextUpWidgetPublication {
    NextUpWidgetPublication(
      update: NextUpWidgetUpdate(
        content: content,
        isShown: isShown,
        isSavedCopy: cacheNote != nil || timeline.isShowingCachedOverview,
        isAccessRefused: isAccessRefused || timeline.isAccessRefused,
        queuedCount: suggestionsPendingCount,
        isParent: isParent,
        athleteFullName: athleteFullName,
        schoolName: { schoolNames[$0] }),
      loadedAt: lastLoadedAt)
  }
}
