#if DEBUG
import SwiftUI

/// Debug-only launch target (`--home-widgets-gallery <scenario>`): the real `DashboardWidgetStack` and hint driven by
/// the real `DashboardWidgetEmptiness` rules over fixed data, so UI tests see what an account renders without
/// signing in. Compiled out of Release.
struct HomeWidgetsGalleryApp: App {
  var body: some Scene {
    WindowGroup { HomeWidgetsGalleryView(scenario: HomeWidgetsGalleryView.Scenario.fromLaunchArguments()) }
  }
}

struct HomeWidgetsGalleryView: View {
  enum Scenario: String {
    /// Loaded and nothing to show anywhere.
    case newAccount = "new"
    /// Every widget has something to show.
    case established
    /// Reads still in flight.
    case loading
    /// Every read failed.
    case failed

    static func fromLaunchArguments() -> Scenario {
      LaunchEnvironment.homeWidgetsGalleryScenario(arguments: ProcessInfo.processInfo.arguments)
        .flatMap(Scenario.init(rawValue:)) ?? .newAccount
    }
  }

  let scenario: Scenario
  @State private var tasks: [QuickTask] = []
  private let order = DashboardWidgetID.defaultOrder
  private var visibility: WidgetVisibility {
    var widgets = WidgetVisibility.default
    widgets.recentActivity = false // fetches its own feed from the backend
    return widgets
  }

  private var emptiness: DashboardWidgetEmptiness {
    let hideable = DashboardWidgetID.hideableWhenEmpty
    switch scenario {
    case .newAccount:
      return .init(loads: Dictionary(uniqueKeysWithValues: hideable.map { ($0, .loaded) }), counts: [:])
    case .established:
      return .init(
        loads: Dictionary(uniqueKeysWithValues: hideable.map { ($0, .loaded) }),
        counts: Dictionary(uniqueKeysWithValues: hideable.map { ($0, 1) })
      )
    case .loading:
      return .init()
    case .failed:
      return .init(loads: Dictionary(uniqueKeysWithValues: hideable.map { ($0, .failed) }), counts: [:])
    }
  }

  private var hiddenForEmpty: Set<DashboardWidgetID> { emptiness.hiddenForEmpty(visibility: visibility) }
  private var hasData: Bool { scenario == .established }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 16) {
          DashboardWidgetStack(
            order: order, visibility: visibility,
            suggestions: hasData ? [Self.suggestion] : [], pendingCount: 0,
            familyUnitId: "gallery-family", userId: "gallery-user",
            coachesNeedingFollowup: [], allCoaches: [], allSchools: [],
            events: hasData ? [Self.event] : [], interactionTrends: [], interactionTrendsLastDate: nil,
            metrics: [], schoolsWithOffersPercentage: "0%", interactionsThisMonth: 0,
            daysUntilGraduationFormatted: "--", isEmpty: !hasData,
            athleteSport: nil, athleteGender: nil, graduationYear: nil, userDeadlines: [],
            quickTasks: $tasks,
            onDismissSuggestion: { _ in }, onCompleteSuggestion: { _ in }, onActionCompleted: {},
            onAddTask: { _ in }, onToggleTask: { _ in }, onDeleteTask: { _ in }, onClearCompleted: {},
            emptyWidgets: hiddenForEmpty
          )
          if !hiddenForEmpty.isEmpty {
            DashboardEmptyWidgetsHint()
          }
        }
        .padding()
      }
    }
    .environment(FamilyManager.shared)
    .environment(AuthManager.shared)
  }

  private static let suggestion = Suggestion(
    id: "gallery-1", ruleType: "interaction-gap", message: "It's been 30 days since you contacted State U",
    urgency: .high, actionType: "log_interaction", relatedSchoolId: nil, dismissed: false, completed: false,
    pendingSurface: nil, surfacedAt: "2026-02-01T12:00:00Z"
  )

  private static let event = FullEvent(
    id: "gallery-event", name: "Spring showcase", type: "showcase", schoolId: nil, location: nil, address: nil,
    city: nil, state: nil, startDate: "2099-04-12", startTime: nil, endDate: nil, endTime: nil,
    checkinTime: nil, url: nil, description: nil, eventSource: nil, cost: nil, registered: false,
    attended: false, performanceNotes: nil, userId: "gallery-user", createdAt: "2026-02-17T00:00:00Z",
    coachesPresent: nil, updatedAt: "2026-02-17T00:00:00Z"
  )
}
#endif
