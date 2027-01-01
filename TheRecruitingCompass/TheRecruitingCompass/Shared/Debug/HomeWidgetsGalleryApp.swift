#if DEBUG
import Supabase
import SwiftUI

/// Debug-only launch target (`--home-widgets-gallery <scenario>`): the real `DashboardWidgetsBlock` (the same view
/// the Home screen renders, hint included) over a real `DashboardViewModel` filled with fixed data, so UI tests see
/// what an account renders without signing in. Compiled out of Release.
struct HomeWidgetsGalleryApp: App {
  var body: some Scene {
    WindowGroup {
      if let playbook = ParentPlaybookGalleryView.Scenario.fromLaunchArguments() {
        ParentPlaybookGalleryView(scenario: playbook)
      } else {
        HomeWidgetsGalleryView(scenario: HomeWidgetsGalleryView.Scenario.fromLaunchArguments())
      }
    }
  }
}

struct HomeWidgetsGalleryView: View {
  enum Scenario: String {
    /// Loaded and nothing to show anywhere.
    case newAccount = "new"
    /// Every hideable widget has something to show.
    case established
    /// Reads still in flight.
    case loading
    /// Every read failed.
    case failed
    /// Some widgets loaded empty while one failed and one is still loading.
    case mixed
    /// Loaded and empty, laid out as the iPad 4+2 grid renders it: the widget block twice (main column and sidebar).
    case newRegular = "new-regular"
    /// The Dashboard settings screen (Profile > Dashboard widgets).
    case settings
    /// The Next up card for a player who just signed up, an established player, and a parent with a failed source.
    case nextUpNew = "next-up-new"
    case nextUpEstablished = "next-up-established"
    case nextUpParentFailed = "next-up-parent-failed"
    /// Saved setup progress unreadable with nothing else to show, and school / coach counts unreadable.
    case nextUpSetupFailed = "next-up-setup-failed"
    case nextUpCountsFailed = "next-up-counts-failed"
    /// Help's "Phases & letters" page, which explains the pace.
    case helpPhases = "help-phases"
    /// How the plan works, still to be read: with a pace, for a parent, and with no graduation year on file.
    case planIntro = "plan-intro"
    case planIntroParent = "plan-intro-parent"
    case planNoYear = "plan-no-year"
    /// "Since you were away" above Next up: every line, only upcoming dates, and a dismissal that failed.
    case away
    /// A parent before their athlete joins: nothing yet, one school with an invite waiting, and a failed read.
    case parentNew = "parent-new"
    case parentInvited = "parent-invited"
    case parentFailed = "parent-failed"
    /// "Viewing Sam's recruiting": one athlete, and two with the task note.
    case viewingOne = "viewing-one"
    case viewingTwo = "viewing-two"
    case awayComingUp = "away-coming-up"
    case awayDismissFailed = "away-dismiss-failed"

    /// Home painted from the saved dashboard: while the refresh runs, and after it failed.
    case cached
    case cachedFailed = "cached-failed"
    case cachedDenied = "cached-denied"

    static func fromLaunchArguments() -> Scenario {
      LaunchEnvironment.homeWidgetsGalleryScenario(arguments: ProcessInfo.processInfo.arguments)
        .flatMap(Scenario.init(rawValue:)) ?? .newAccount
    }
  }

  @State private var viewModel: DashboardViewModel
  @State private var feed: ActivityFeedViewModel

  init(scenario: Scenario) {
    self.scenario = scenario
    let model = DashboardViewModel()
    let feed = ActivityFeedViewModel()
    Self.fill(model, feed, scenario)
    _viewModel = State(initialValue: model)
    _feed = State(initialValue: feed)
  }

  private let scenario: Scenario

  var body: some View {
    NavigationStack {
      switch scenario {
      case .settings:
        DashboardCustomizationView(preferenceService: PreferencePreviewMock(defaultValue: DashboardWidgetVisibility.default))
      case .newRegular:
        ScrollView {
          // Same two passes `DashboardView.dashboardRegularLayout` makes, on the real grid forced to its iPad layout.
          AdaptiveDashboardGrid {
            block(excludeWidthClasses: [.sidebar])
          } sidebarContent: {
            block(onlyWidthClasses: [.sidebar])
          }
          .environment(\.horizontalSizeClass, .regular)
          .padding()
        }
      case .cached, .cachedFailed, .cachedDenied:
        ScrollView { cachedHome.padding() }
      case .helpPhases:
        HelpSectionDetailView(section: .phases)
      case .nextUpNew, .nextUpEstablished, .nextUpParentFailed, .nextUpSetupFailed, .nextUpCountsFailed, .planIntro,
        .planIntroParent, .planNoYear:
        ScrollView { Self.nextUpCard(scenario).padding() }
          .background(Color(.systemGroupedBackground))
      case .parentNew, .parentInvited, .parentFailed:
        ScrollView { Self.parentCard(scenario).padding() }
          .background(Color(.systemGroupedBackground))
      case .viewingOne, .viewingTwo:
        VStack(spacing: 0) {
          Self.viewingBar(scenario)
          ScrollView { Self.nextUpCard(.nextUpEstablished).padding() }
        }
        .background(Color(.systemGroupedBackground))
      case .away, .awayComingUp, .awayDismissFailed:
        ScrollView {
          VStack(spacing: 24) {
            Self.awayCard(scenario)
            Self.nextUpCard(.nextUpEstablished)
          }
          .padding()
        }
        .background(Color(.systemGroupedBackground))
      default:
        ScrollView { block().padding() }
      }
    }
    .environment(FamilyManager.shared)
    .environment(AuthManager.shared)
  }

  /// The note and stat cards `DashboardView` shows, plus a stand-in for the refresh landing.
  @ViewBuilder private var cachedHome: some View {
    VStack(spacing: 24) {
      DashboardCacheNoteView(note: viewModel.cacheNote)
      if let stats = viewModel.stats {
        DashboardStatsCardsSection(stats: stats, visibility: viewModel.widgetVisibility.statsCards)
      }
      Button("Finish refresh") {
        if scenario == .cachedDenied {
          viewModel.dropDashboardIfAccessDenied(
            PostgrestError(code: "42501", message: "gallery"), requestedFor: Self.cacheScope, generation: 0)
        } else {
          viewModel.stats = Self.stats(3)
          viewModel.cacheNote = nil
        }
      }
    }
  }

  private func block(
    excludeWidthClasses: Set<WidgetWidth>? = nil, onlyWidthClasses: Set<WidgetWidth>? = nil
  ) -> some View {
    DashboardWidgetsBlock(
      viewModel: viewModel,
      refreshTriggers: DashboardRefreshTriggers(
        fetchDashboardData: {}, refreshDashboard: {}, refreshFirstRunSignals: {}, refreshFirstRunSignalsIfIdle: {}
      ),
      excludeWidthClasses: excludeWidthClasses,
      onlyWidthClasses: onlyWidthClasses,
      recentActivityFeed: feed
    )
  }

  private static func parentCard(_ scenario: Scenario) -> some View {
    let invited = scenario == .parentInvited
    return ParentDayOneCard(
      phase: scenario == .parentFailed
        ? .failed
        : .ready(ParentDayOne.steps(schools: invited ? 1 : 0, coaches: 0, events: 0, invited: invited)),
      athleteFirstName: "Sam",
      favoriteSchoolName: invited ? "State University" : nil,
      coachSchool: invited ? FirstCoachSchool(id: "state", name: "State University") : nil,
      invite: invited ? .init(email: "sam@example.com", isExpired: false, canResend: true, outcome: .sent) : nil,
      athleteSteps: scenario == .parentFailed
        ? []
        : [task("1", "Take official SAT or ACT", "Official test scores are required for college eligibility.")],
      athleteStepsHeading: FirstRunCopy.pendingStepsHeading(athleteFirstName: "Sam", grade: 11),
      athleteStepsNote: FirstRunCopy.pendingStepsNote(athleteFirstName: "Sam"),
      onOpen: { _ in }, onResend: {}, onRetry: {}
    )
  }

  private static func viewingBar(_ scenario: Scenario) -> some View {
    let isTwo = scenario == .viewingTwo
    return ViewingAthleteBar(
      athleteFullName: "Sam Rivera", showsTaskNote: isTwo,
      choices: isTwo ? [.init(id: "1", label: "Sam's Family"), .init(id: "2", label: "Alex's Family")] : [],
      selectedFamilyId: "1")
  }

  private static func awayCard(_ scenario: Scenario) -> some View {
    let onlyDates = scenario == .awayComingUp
    return AwaySummaryCard(
      summary: AwaySummary(
        awaySince: "2026-12-02T17:00:00Z", coachEmails: onlyDates ? 0 : 2, familyInteractions: onlyDates ? 0 : 3,
        events: 1, deadlines: 1, offerDeadlines: 1),
      dismissFailed: scenario == .awayDismissFailed, onOpen: { _ in }, onDismiss: {}
    )
  }

  private static func nextUpCard(_ scenario: Scenario) -> some View {
    var input = NextUpContent.Input()
    input.tasks = [
      task("1", "Take official SAT or ACT", "Official test scores are required for college eligibility."),
      task("2", "Maintain GPA (3.0+ target)", "Junior year grades are most important to colleges.")
    ]
    input.progress.completeItem(.sport)
    input.schoolCount = 0
    input.coachCount = 0
    if scenario != .nextUpNew, scenario != .planNoYear {
      input.schoolCount = 1
      input.coachCount = 1
      input.suggestions = [suggestion]
    }
    if scenario == .nextUpParentFailed {
      input.suggestions = []
      input.suggestionsLoad = .failed
    }
    if scenario == .nextUpParentFailed || scenario == .planIntroParent {
      input.isParent = true
      input.athleteFullName = "Sam Rivera"
    }
    if scenario == .nextUpSetupFailed {
      input.progress = .empty
      input.progressFailed = true
      input.suggestions = []
      input.tasks = []
    }
    if scenario == .nextUpCountsFailed {
      input.schoolCount = 0
      input.coachCount = 0
      input.countsFailed = true
    }
    return NextUpCard(
      summary: .init(
        phase: scenario == .planNoYear ? nil : .junior,
        needsGraduationYear: scenario == .planNoYear,
        pace: pace(for: scenario),
        favoriteSchoolName: input.schoolCount == 0 ? nil : "State University", nextSteps: input.tasks,
        stepsUnavailable: false),
      content: NextUpContent(input),
      parentViewingAthleteName: input.athleteFullName,
      isParent: input.athleteFullName != nil,
      showsIntro: [.planIntro, .planIntroParent, .planNoYear].contains(scenario),
      actions: .init()
    )
  }

  private static func pace(for scenario: Scenario) -> PaceRow.Pace? {
    guard [.nextUpEstablished, .planIntro, .planIntroParent].contains(scenario) else { return nil }
    return .init(StatusScore(
      score: 60, label: scenario == .planIntroParent ? .atRisk : .slightlyBehind,
      breakdown: .init(
        taskCompletionRate: 40, interactionFrequencyScore: 90, coachInterestScore: 60, academicStandingScore: 50)))
  }

  private static func task(_ id: String, _ title: String, _ why: String) -> WhatMattersItem {
    WhatMattersItem(taskId: id, title: title, whyItMatters: why, category: "academics", priority: 1, isRequired: true)
  }

  private static func fill(_ model: DashboardViewModel, _ feed: ActivityFeedViewModel, _ scenario: Scenario) {
    let hideable = DashboardWidgetID.hideableWhenEmpty
    switch scenario {
    case .newAccount, .newRegular, .settings, .helpPhases, .nextUpNew, .nextUpEstablished, .nextUpParentFailed,
         .nextUpSetupFailed, .nextUpCountsFailed, .planIntro,
         .planIntroParent, .planNoYear, .away, .awayComingUp, .awayDismissFailed, .parentNew,
         .parentInvited, .parentFailed, .viewingOne, .viewingTwo:
      model.stats = stats(0)
      model.widgetLoads = Dictionary(uniqueKeysWithValues: hideable.map { ($0, .loaded) })
    case .cached, .cachedFailed, .cachedDenied:
      model.showCached(
        DashboardBody(
          stats: stats(9), events: [], schools: [], coachesNeedingFollowup: [], followupTotal: 0, coachTotal: 9,
          interactionTrends: [], interactionTrendsLastDate: nil, metrics: []),
        savedAt: Date.now.addingTimeInterval(-7200),
        scope: cacheScope)
      if scenario == .cachedFailed { _ = model.keepCachedDashboardAfterFailure() }
    case .established:
      model.stats = stats(3)
      model.widgetLoads = Dictionary(uniqueKeysWithValues: hideable.map { ($0, .loaded) })
      model.suggestions = [suggestion]
      model.events = [event]
      model.coachesNeedingFollowup = [coach]
      model.metrics = [metric]
      model.interactionTrends = [InteractionTrend(id: "t1", date: "2026-12-01T00:00:00Z", count: 2)]
      feed.activities = [activity]
    case .mixed:
      model.stats = stats(0)
      model.widgetLoads = Dictionary(uniqueKeysWithValues: hideable.map { ($0, .loaded) })
      model.widgetLoads[.upcomingEvents] = .failed
      model.widgetLoads[.interactionTrends] = nil
    case .loading:
      feed.isLoading = true
    case .failed:
      model.widgetLoads = Dictionary(uniqueKeysWithValues: hideable.map { ($0, .failed) })
      feed.errorMessage = "Couldn't load recent activity."
    }
  }

  private static let cacheScope = DashboardCacheScope(
    userId: "gallery", familyUnitId: "gallery", athleteId: "gallery", role: "player")

  private static func stats(_ count: Int) -> DashboardStats {
    DashboardStats(
      coachCount: count, schoolCount: count, interactionCount: count, totalOffers: 0, acceptedOffers: 0,
      acceptanceRate: nil, interactionsThisMonth: count
    )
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

  private static let coach = Coach(
    id: "gallery-coach", firstName: "Pat", lastName: "Lee", email: nil, phone: nil, position: "head",
    schoolId: "gallery-school", twitterHandle: nil, instagramHandle: nil, notes: nil, lastContactDate: nil,
    createdAt: "2026-02-10T00:00:00Z", updatedAt: "2026-02-10T00:00:00Z"
  )

  private static let metric = PerformanceMetric(
    id: "gallery-metric", userId: "gallery-user", metricType: MetricType(rawValue: "velocity"), value: 82.5,
    unit: "mph", recordedDate: Date(timeIntervalSince1970: 1_765_000_000), eventId: nil, verified: false,
    notes: nil, createdAt: Date(timeIntervalSince1970: 1_765_000_000), updatedAt: Date(timeIntervalSince1970: 1_765_000_000)
  )

  private static let activity = ActivityEvent(
    id: "gallery-activity", type: .interaction, timestamp: Date(timeIntervalSince1970: 1_765_000_000),
    title: "Emailed Coach Lee", description: "Emailed Coach Lee", icon: "envelope", entityType: nil, entityId: nil,
    entityName: nil, isClickable: false, clickUrl: nil, actorUserId: nil
  )
}
#endif
