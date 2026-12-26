import Foundation

/// Where one widget's data stands. Only `.loaded` can make a widget empty: a widget that is still loading keeps its
/// placeholder (no flicker) and one that failed keeps showing so the failure is not mistaken for "no data".
enum DashboardWidgetLoad: Equatable {
  case loading
  case loaded
  case failed
}

extension DashboardWidgetID {
  /// Widgets that are entry points or always meaningful stay on the dashboard even with nothing in them.
  var hidesWhenEmpty: Bool {
    switch self {
    case .actionItems, .quickTasks, .recruitingCalendar: return false
    case .coachFollowup, .upcomingEvents, .atAGlance,
         .performance, .interactionTrends, .recentActivity: return true
    }
  }

  /// The widget fetches its own feed, so it hides itself and reports back; the stack must still mount it
  /// or it could never notice that data arrived.
  var reportsOwnEmptiness: Bool { self == .recentActivity }

  /// Under a widget's name in Dashboard settings, so a user who switches an empty widget on isn't left wondering.
  var shownWhenThereIsDataNote: String? {
    if self == .actionItems { return String(localized: "Shown in Next up, at the top of Home") }
    return hidesWhenEmpty ? String(localized: "Shown when there's data") : nil
  }

  static let hideableWhenEmpty: [DashboardWidgetID] = allCases.filter(\.hidesWhenEmpty)
}

/// Pure empty rules for the home widgets, mirrored by the web dashboard (recruiting-compass-web#1384).
/// `counts` is how many items each widget would show; a widget with no entry is treated as loading.
struct DashboardWidgetEmptiness: Equatable {
  var loads: [DashboardWidgetID: DashboardWidgetLoad] = [:]
  var counts: [DashboardWidgetID: Int] = [:]

  /// True only for a widget that may hide, finished loading without error, and has nothing to show.
  func isEmpty(_ id: DashboardWidgetID) -> Bool {
    guard id.hidesWhenEmpty, loads[id] == .loaded else { return false }
    return (counts[id] ?? 0) == 0
  }

  /// The empty widgets the user can currently see, which is what the single unlock hint is about.
  /// A widget the user turned off is not hidden for being empty: it is hidden by choice.
  func hiddenForEmpty(visibility: WidgetVisibility) -> Set<DashboardWidgetID> {
    Set(DashboardWidgetID.hideableWhenEmpty.filter { isEmpty($0) && visibility[keyPath: $0.visibilityKeyPath] })
  }
}
