import SwiftUI

struct DashboardView: View {
  @State private var viewModel = DashboardViewModel()
  @State private var timelineViewModel = TimelineViewModel()
  @State private var pendingAthleteViewModel = PendingAthleteViewModel()
  @State private var showParentWizard = false
  @State private var parentOnboardingWizardViewModel = ParentOnboardingWizardViewModel()
  @State private var showAddSchool = false
  @State private var realtimeService: DashboardRealtimeService?
  @State private var realtimeDebouncer = RefreshDebouncer()
  @State private var guardianStatusViewModel = GuardianStatusViewModel()
  @State private var emailVerificationBannerViewModel = EmailVerificationBannerViewModel()
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @Environment(EntitlementStore.self) private var entitlementStore: EntitlementStore?
  @State private var dismissedFoundingFamilyIds: Set<String> = []
  @Environment(\.openMoreSection) private var openMoreSection
  @Environment(\.horizontalSizeClass) private var sizeClass

  private var nuxProgressManager: NuxProgressManager { .shared }

  private var showsPendingAthleteCard: Bool {
    FirstRunCopy.showsPendingAthleteCard(
      isParent: familyManager.currentMember?.isParent == true,
      membership: familyManager.membership,
      athleteCount: familyManager.athletes.count
    )
  }

  private var showsFoundingBanner: Bool {
    FoundingBanner.isVisible(
      subscription: entitlementStore?.subscription,
      dismissals: FoundingBannerDismissals(),
      sessionDismissed: dismissedFoundingFamilyIds
    )
  }

  init(viewModel: DashboardViewModel? = nil, emailVerificationBannerViewModel: EmailVerificationBannerViewModel? = nil) {
    if let viewModel {
      _viewModel = State(initialValue: viewModel)
    }
    if let emailVerificationBannerViewModel {
      _emailVerificationBannerViewModel = State(initialValue: emailVerificationBannerViewModel)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
        if viewModel.isParentPreviewMode {
          ParentPreviewBanner(
            athleteName: viewModel.selectedAthleteName,
            onDismiss: {
              viewModel.exitParentPreview()
            }
          )
        }

        if familyManager.currentMember?.isParent == true && !viewModel.isParentPreviewMode
          && featureFlags.isEnabled(.familyInvites) {
          ParentOnboardingBanner(onInviteTapped: {
            showParentWizard = true
          })
            .padding(.horizontal)
            .padding(.top, 8)
        }

        if familyManager.currentMember?.isAthlete == true {
          GuardianPendingBanner(viewModel: guardianStatusViewModel)
        }

        TrialBanner()

        if showsFoundingBanner, let familyUnitId = familyManager.familyUnitId {
          FoundingBanner {
            FoundingBannerDismissals().dismiss(familyUnitId: familyUnitId)
            dismissedFoundingFamilyIds.insert(familyUnitId)
          }
        }

        EmailVerificationBanner(
          viewModel: emailVerificationBannerViewModel,
          guardian: EmailVerificationBannerVisibility.guardian(for: familyManager.currentMember, lookup: guardianStatusViewModel)
        )

        ScrollView {
          if sizeClass == .regular {
            dashboardRegularLayout
          } else {
            dashboardCompactLayout
          }
        }
        .refreshable {
          // Independent reads; run together so the spinner lasts as long as the slowest, not the sum.
          async let dashboard: Void = viewModel.refresh()
          async let timeline: Void = loadTimelineSummaryIfShown()
          async let pending: Void = reloadPendingAthleteIfShown()
          _ = await (dashboard, timeline, pending)
        }
      }
      .navigationTitle("Dashboard")
      .navigationBarTitleDisplayMode(.inline)
      .sheet(isPresented: $showParentWizard) {
        InviteAthleteView(
          viewModel: parentOnboardingWizardViewModel,
          onDismiss: {
            showParentWizard = false
            Task { await familyManager.loadFamilyData() }
          }
        )
      }
      .onChange(of: showParentWizard) { _, isShowing in
        if !isShowing {
          parentOnboardingWizardViewModel = ParentOnboardingWizardViewModel()
        }
      }
      .sheet(
        isPresented: $showAddSchool,
        onDismiss: {
          Task { await refreshTriggers.addSchoolSheetDismissed() }
        },
        content: {
          NewSchoolSheet(
            familyUnitId: FamilyUnitID.normalized(familyManager.currentMember?.familyUnitId),
            userId: authManager.user?.id ?? ""
          )
        }
      )
      .task {
        viewModel.isSummaryRPCEnabled = { [featureFlags] in featureFlags.isEnabled(.dashboardSummaryRPC) }
        await viewModel.loadIfStale()
      }
      .task {
        await subscribeRealtime()
      }
      // Keyed on the athlete being viewed, not `selectedAthleteId`: for a player that selection goes from
      // nil to their own member row once the family loads, which is the same athlete and no reason to reload.
      // The summary card is replaced by the pending-athlete card, so it is only read when it will be shown.
      .task(id: TimelineLoadKey(athleteId: timelineViewModel.currentAthleteId, isShown: !showsPendingAthleteCard)) {
        await loadTimelineSummaryIfShown()
      }
      // A parent whose athlete has not joined sees the family's school and steps; the id changes on a family
      // switch, and `showsPendingAthleteCard` turns false the moment the athlete joins.
      .task(id: showsPendingAthleteCard ? familyManager.familyUnitId : nil) {
        await pendingAthleteViewModel.load(familyUnitId: showsPendingAthleteCard ? familyManager.familyUnitId : nil)
      }
      .onAppear {
        Task {
          await refreshTriggers.screenAppeared()
          // A school added from the Schools tab must show up on return.
          if showsPendingAthleteCard { await pendingAthleteViewModel.load(familyUnitId: familyManager.familyUnitId) }
        }
      }
      .task {
        if let userId = authManager.user?.id {
          await nuxProgressManager.load(userId: userId)
        }
      }
      .onChange(of: familyManager.familyUnitId) { _, _ in
        let service = realtimeService
        realtimeService = nil
        Task {
          await service?.unsubscribe()
          await subscribeRealtime()
        }
      }
  }

  private struct TimelineLoadKey: Hashable {
    let athleteId: String?
    let isShown: Bool
  }

  private func loadTimelineSummaryIfShown() async {
    guard !showsPendingAthleteCard else { return }
    await timelineViewModel.loadSummary()
  }

  private func reloadPendingAthleteIfShown() async {
    guard showsPendingAthleteCard else { return }
    await pendingAthleteViewModel.load(familyUnitId: familyManager.familyUnitId)
  }

  private var refreshTriggers: DashboardRefreshTriggers {
    DashboardRefreshTriggers(dashboard: viewModel, timeline: timelineViewModel)
  }

  private func subscribeRealtime() async {
    guard realtimeService == nil, let familyUnitId = familyManager.familyUnitId else { return }
    let service = DashboardRealtimeService()
    realtimeService = service
    do {
      try await service.subscribe(familyUnitId: familyUnitId) { [viewModel, realtimeDebouncer, refreshTriggers] in
        viewModel.noteRealtimeEvent()
        realtimeDebouncer.schedule { await refreshTriggers.realtimeEventReceived() }
      }
    } catch {
      // Non-fatal — dashboard still works with pull-to-refresh
    }
  }

  // MARK: - Compact Layout (iPhone — identical to pre-iPad layout)

  @ViewBuilder
  private var dashboardCompactLayout: some View {
    VStack(spacing: 24) {
      dashboardTopSection

      nuxWidgets

      if viewModel.showsWidgets {
        dashboardAllWidgets()
        emptyWidgetsHint
      }

      DashboardPublicProfileCard(
        targetUserId: PublicProfileTarget.userId(
          user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId)
      )
      .id(familyManager.selectedAthleteId)

      Spacer()
        .frame(height: 32)

      DashboardLogoutButton(
        isLoggingOut: viewModel.isLoggingOut,
        onLogout: { await viewModel.logout() }
      )
    }
    .padding()
  }

  // MARK: - Regular Layout (iPad — 4+2 grid)

  @ViewBuilder
  private var dashboardRegularLayout: some View {
    AdaptiveDashboardGrid {
      VStack(spacing: 24) {
        dashboardTopSection

        nuxWidgets

        if viewModel.showsWidgets {
          dashboardAllWidgets(excludeWidthClasses: [.sidebar])
          emptyWidgetsHint
        }

        Spacer()
          .frame(height: 32)

        DashboardLogoutButton(
          isLoggingOut: viewModel.isLoggingOut,
          onLogout: { await viewModel.logout() }
        )
      }
    } sidebarContent: {
      VStack(spacing: 16) {
        DashboardPublicProfileCard(
          targetUserId: PublicProfileTarget.userId(
            user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId)
        )
        .id(familyManager.selectedAthleteId)

        if viewModel.showsWidgets {
          dashboardAllWidgets(onlyWidthClasses: [.sidebar])
        }
      }
    }
    .padding()
  }

  // MARK: - Shared Sections

  @ViewBuilder
  private var emptyWidgetsHint: some View {
    if !viewModel.widgetsHiddenForEmpty.isEmpty {
      DashboardEmptyWidgetsHint()
    }
  }

  @ViewBuilder
  private var dashboardTopSection: some View {
    Group {
      DashboardHeaderSection(
        isParentPreviewMode: viewModel.isParentPreviewMode,
        selectedAthleteName: viewModel.selectedAthleteName,
        isEmpty: viewModel.isEmpty,
        userFirstName: viewModel.userFirstName
      )

      if showsPendingAthleteCard {
        if pendingAthleteViewModel.isVisible {
          PendingAthleteStepsCard(
            heading: pendingAthleteViewModel.heading,
            note: pendingAthleteViewModel.note,
            favoriteSchoolName: pendingAthleteViewModel.favoriteSchoolName,
            steps: pendingAthleteViewModel.steps
          )
        }
      } else if timelineViewModel.shouldShowNextStepsCard {
        DashboardTimelineSummaryCard(
          content: timelineViewModel.summaryCard,
          onViewTimeline: { openMoreSection(.timeline) }
        )
      }

      // A parent with an athlete selected (the default) is always in preview mode, so the family switcher must not
      // depend on it or a multi-family parent could never reach it.
      if familyManager.currentMember?.isParent == true {
        FamilySwitcher(
          choices: familyManager.familyChoices,
          selectedFamilyId: familyManager.familyUnitId,
          onSelect: { familyId in Task { await familyManager.switchFamily(to: familyId) } }
        )
      }

      if familyManager.currentMember?.isParent == true
        && !viewModel.isParentPreviewMode {
        DashboardAthleteSelectorSection(
          athletes: familyManager.athletes,
          familyLabels: familyManager.familyLabels,
          selectedAthleteId: familyManager.selectedAthleteId,
          onSelect: { athleteId in viewModel.selectAthlete(athleteId) }
        )
      }

      if viewModel.isLoading && viewModel.stats == nil {
        DashboardLoadingSection()
      } else if viewModel.isEmpty && !viewModel.statsLoadFailed {
        EmptyDashboardState(onAddSchool: { showAddSchool = true })
      } else if let stats = viewModel.stats {
        DashboardStatsCardsSection(
          stats: stats,
          visibility: viewModel.widgetVisibility.statsCards
        )
      }

      if let error = viewModel.errorMessage {
        DashboardErrorSection(
          message: error,
          onDismiss: { viewModel.dismissError() }
        )
      }
    }
  }

  // MARK: - NUX Widgets

  @ViewBuilder
  private var nuxWidgets: some View {
    if nuxProgressManager.isLoaded {
      let isParent = familyManager.currentMember?.isParent == true

      GettingStartedChecklistWidget(
        nuxProgress: nuxProgressManager.progress,
        schoolsCount: viewModel.stats?.schoolCount ?? 0,
        coachesCount: viewModel.stats?.coachCount ?? 0,
        profileCompleteness: viewModel.profileCompleteness,
        isParent: isParent,
        onComplete: { key in nuxProgressManager.completeItem(key) },
        onDismiss: { nuxProgressManager.dismissChecklist() },
        onResume: { nuxProgressManager.resumeChecklist() }
      )
      .task(id: viewModel.settledProfileCompleteness) {
        autoEvaluateChecklist()
      }

      ProfileCompletenessCard(
        percentage: viewModel.profileCompleteness,
        missingFields: viewModel.missingProfileFields,
        completedAt: nuxProgressManager.progress.profileCompletion.completedAt
      )

      SchoolRecommendationsWidget(
        recommendations: viewModel.recommendations,
        onAdd: { rec in
          nuxProgressManager.completeItem(.firstSchool)
          Task { await viewModel.addRecommendedSchool(rec) }
        },
        onDismiss: { rec in
          Task { await viewModel.dismissRecommendation(rec) }
        }
      )
    }
  }

  private func autoEvaluateChecklist() {
    let schoolCount = viewModel.stats?.schoolCount ?? 0
    let coachCount = viewModel.stats?.coachCount ?? 0
    let completeness = viewModel.settledProfileCompleteness

    if schoolCount > 0 { nuxProgressManager.completeItem(.firstSchool) }
    if coachCount > 0 { nuxProgressManager.completeItem(.firstCoach) }
    if let completeness, completeness >= 0.80 { nuxProgressManager.completeItem(.profile80) }
    if viewModel.athleteSport != nil { nuxProgressManager.completeItem(.sport) }
    if viewModel.playerDetails?.gpa != nil ||
       viewModel.playerDetails?.satScore != nil ||
       viewModel.playerDetails?.actScore != nil {
      nuxProgressManager.completeItem(.academics)
    }
    if familyManager.familyMembers.count > 1 { nuxProgressManager.completeItem(.inviteFamily) }
    if let completeness { nuxProgressManager.updateProfileCompletion(percentage: completeness) }
  }

  @ViewBuilder
  private func dashboardAllWidgets(
    excludeWidthClasses: Set<WidgetWidth>? = nil,
    onlyWidthClasses: Set<WidgetWidth>? = nil
  ) -> some View {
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
      onDismissSuggestion: { id in
        Task { await viewModel.dismissSuggestion(id) }
      },
      onCompleteSuggestion: { id in
        Task { await viewModel.completeSuggestion(id) }
      },
      onActionCompleted: {
        Task { await refreshTriggers.actionCompleted() }
      },
      onAddTask: viewModel.addTask,
      onToggleTask: viewModel.toggleTaskCompletion,
      onDeleteTask: viewModel.deleteTask,
      onClearCompleted: viewModel.clearCompletedTasks,
      onCoachContacted: {
        Task { await refreshTriggers.coachContacted() }
      },
      onEventCreated: {
        Task { await viewModel.fetchDashboardData() }
      },
      excludeWidthClasses: excludeWidthClasses,
      onlyWidthClasses: onlyWidthClasses,
      emptyWidgets: viewModel.widgetsHiddenForEmpty,
      onRecentActivityEmptyChange: { viewModel.setRecentActivityEmpty($0) }
    )
  }
}

// MARK: - Dashboard Sub-views

private struct DashboardHeaderSection: View {
  let isParentPreviewMode: Bool
  let selectedAthleteName: String
  let isEmpty: Bool
  let userFirstName: String

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if isParentPreviewMode {
        Text("\(selectedAthleteName)'s dashboard")
          .font(.brand(.title2))
          .bold()
          .accessibilityAddTraits(.isHeader)
      } else {
        Text(isEmpty
          ? String(localized: "Welcome, \(userFirstName)!")
          : String(localized: "Welcome back, \(userFirstName)!"))
          .font(.brand(.title2))
          .bold()
          .accessibilityAddTraits(.isHeader)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct DashboardAthleteSelectorSection: View {
  let athletes: [FamilyMember]
  let familyLabels: [String: String]
  let selectedAthleteId: String?
  let onSelect: (String) -> Void

  var body: some View {
    AthleteSelector(
      athletes: athletes,
      familyLabels: familyLabels,
      selectedAthleteId: selectedAthleteId,
      onSelect: onSelect
    )
  }
}

private struct DashboardLoadingSection: View {
  var body: some View {
    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
      ForEach(0..<6, id: \.self) { _ in
        StatCard(
          title: String(localized: "Loading"),
          count: 0,
          icon: "circle",
          metric: .schools,
          isEnabled: false,
          destination: nil
        )
        .redacted(reason: .placeholder)
      }
    }
  }
}

private struct DashboardErrorSection: View {
  let message: String
  let onDismiss: () -> Void

  var body: some View {
    ErrorBanner(message: message, onDismiss: onDismiss)
      .accessibilityAddTraits(.updatesFrequently)
  }
}

private struct DashboardLogoutButton: View {
  let isLoggingOut: Bool
  let onLogout: () async -> Void

  var body: some View {
    Button(
      action: { Task { await onLogout() } },
      label: {
        HStack {
          Image(systemName: "rectangle.portrait.and.arrow.right")
            .accessibilityHidden(true)
          Text(isLoggingOut ? String(localized: "Logging out...") : String(localized: "Log out"))
            .font(.brand(.callout, weight: .semibold))
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 48)
        .foregroundStyle(.white)
        .background(Color.Brand.red600)
        .clipShape(.rect(cornerRadius: 8))
      }
    )
    .disabled(isLoggingOut)
    .opacity(isLoggingOut ? 0.6 : 1)
    .padding(.horizontal)
    .accessibilityLabel(isLoggingOut ? String(localized: "Logging out") : String(localized: "Log out"))
    .accessibilityHint("Ends your session and returns to the login screen")
  }
}

#Preview {
  DashboardView()
    .environment(AuthManager.shared)
    .environment(FamilyManager.shared)
}
