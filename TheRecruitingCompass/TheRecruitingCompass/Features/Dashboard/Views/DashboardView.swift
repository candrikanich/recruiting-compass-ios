import SwiftUI

struct DashboardView: View {
  @State private var viewModel = DashboardViewModel()
  @State private var timelineViewModel = TimelineViewModel()
  @State private var pendingAthleteViewModel = PendingAthleteViewModel()
  @State private var awayViewModel = AwaySummaryViewModel()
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
  @Environment(\.openCalendar) private var openCalendar
  @Environment(\.switchTab) private var switchTab
  @Binding private var pendingNextUp: NextUpDestination?
  @State private var nextUpSheet: NextUpSheet?
  @State private var dayOneSheet: DayOneSheet?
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

  init(
    viewModel: DashboardViewModel? = nil, emailVerificationBannerViewModel: EmailVerificationBannerViewModel? = nil,
    pendingNextUp: Binding<NextUpDestination?> = .constant(nil)
  ) {
    _pendingNextUp = pendingNextUp
    if let viewModel {
      _viewModel = State(initialValue: viewModel)
    }
    if let emailVerificationBannerViewModel {
      _emailVerificationBannerViewModel = State(initialValue: emailVerificationBannerViewModel)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
        if viewModel.isViewingAthlete {
          ViewingAthleteBar(
            athleteFullName: familyManager.selectedAthlete?.user?.fullName,
            choices: familyManager.familyChoices,
            selectedFamilyId: familyManager.familyUnitId,
            onSwitch: switchFamily
          )
        }

        if familyManager.currentMember?.isAthlete == true {
          GuardianPendingBanner(viewModel: guardianStatusViewModel)
        }

        TrialBanner()
        ReadOnlyBanner()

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
      .navigationTitle("Home")
      .navigationBarTitleDisplayMode(.inline)
      .sheet(isPresented: $showParentWizard) {
        InviteAthleteView(
          viewModel: parentOnboardingWizardViewModel,
          onDismiss: {
            showParentWizard = false
            Task {
              await familyManager.loadFamilyData()
              await reloadPendingAthleteIfShown()
            }
          }
        )
      }
      .sheet(
        isPresented: $showAddSchool,
        onDismiss: {
          Task {
            await refreshTriggers.addSchoolSheetDismissed()
            await reloadPendingAthleteIfShown()
          }
        },
        content: {
          NewSchoolSheet(
            familyUnitId: FamilyUnitID.normalized(familyManager.currentMember?.familyUnitId),
            userId: authManager.user?.id ?? ""
          )
        }
      )
      // Here rather than on the card, which goes away when the athlete joins and would take a half-filled form with it.
      .sheet(item: $dayOneSheet, onDismiss: { Task { await reloadDayOne() } }, content: { sheet in
        switch sheet {
        case .coach:
          NewCoachSheet(familyUnitId: viewModel.currentFamilyUnitId, userId: viewModel.actingUserId)
        case .event:
          if let familyUnitId = viewModel.currentFamilyUnitId {
            NavigationStack {
              CreateEventView(
                eventsService: EventsServiceImpl(),
                userId: viewModel.actingUserId,
                familyUnitId: familyUnitId,
                onEventCreated: { _ in dayOneSheet = nil }
              )
            }
          }
        }
      })
      // Keyed on the athlete: a family reload can select one by itself (an invited player just joined).
      .writeGated(by: viewModel.writeGate)
      .task(id: viewModel.nextUpOwnerId) {
        viewModel.isSummaryRPCEnabled = { [featureFlags] in featureFlags.isEnabled(.dashboardSummaryRPC) }
        await viewModel.loadIfStale()
      }
      .recordsHomeVisits(
        awayViewModel,
        athleteId: familyManager.familyUnitId == nil || showsPendingAthleteCard ? nil : viewModel.nextUpOwnerId)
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
          await reloadPendingAthleteIfShown()
        }
      }
      .task {
        if let userId = authManager.user?.id {
          await nuxProgressManager.load(userId: userId)
        }
      }
      .task(id: setupCreditKey) {
        autoEvaluateChecklist()
      }
      .onChange(of: widgetPublication, initial: true) { _, publication in
        publication.update.apply(to: .shared, isSignedIn: authManager.isAuthenticated)
      }
      .onChange(of: pendingNextUp, initial: true) { _, destination in
        guard let destination else { return }
        pendingNextUp = nil
        openNextUp(destination)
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
    timelineViewModel.isOverviewEnabled = { [featureFlags] in featureFlags.isEnabled(.athleteOverview) }
    await timelineViewModel.loadSummary()
  }

  private func reloadPendingAthleteIfShown() async {
    guard showsPendingAthleteCard else { return }
    // An accepted invite leaves the pending list the moment the athlete joins: look for them first, or the card
    // would ask for the invite again.
    await familyManager.loadFamilyData(unlessFresherThan: 10)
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
  private var dashboardTopSection: some View {
    Group {
      // The bar above already says whose dashboard this is.
      if !viewModel.isViewingAthlete {
        DashboardHeaderSection(isEmpty: viewModel.isEmpty, userFirstName: viewModel.userFirstName)
      }

      AwaySummarySection(viewModel: awayViewModel)

      if showsPendingAthleteCard {
        parentDayOneCard
      } else {
        nextUpCard
      }

      // With an athlete, the bar at the top carries the switcher; a family without one still needs a way back.
      if familyManager.currentMember?.isParent == true, !viewModel.isViewingAthlete {
        FamilySwitcher(
          choices: familyManager.familyChoices,
          selectedFamilyId: familyManager.familyUnitId,
          onSelect: switchFamily
        )
      }

      if viewModel.isLoading && viewModel.stats == nil {
        DashboardLoadingSection()
      } else if viewModel.isEmpty && !viewModel.statsLoadFailed {
        // Next up already leads with "Add your first school"; asking twice is the clutter it replaced.
        if !showsPendingAthleteCard, !nextUpContent.isLoading, !nextUpContent.asksForFirstSchool {
          EmptyDashboardState(onAddSchool: { showAddSchool = true })
        }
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
      SchoolRecommendationsWidget(
        recommendations: viewModel.recommendations,
        onAdd: { rec in
          Task { await viewModel.addRecommendedSchool(rec) }
        },
        onDismiss: { rec in
          Task { await viewModel.dismissRecommendation(rec) }
        }
      )
    }
  }

  /// What crediting finished setup steps depends on; it runs again when any of these land.
  private struct SetupCreditKey: Hashable {
    let isLoaded: Bool
    let completeness: Double?
    let hasSchool: Bool
    let hasCoach: Bool
  }

  private var setupCreditKey: SetupCreditKey {
    SetupCreditKey(
      isLoaded: nuxProgressManager.isLoaded,
      completeness: viewModel.settledProfileCompleteness,
      hasSchool: (viewModel.stats?.schoolCount ?? 0) > 0,
      hasCoach: (viewModel.stats?.coachCount ?? 0) > 0
    )
  }

  private func autoEvaluateChecklist() {
    guard nuxProgressManager.isLoaded else { return }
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
    DashboardWidgetsBlock(
      viewModel: viewModel,
      refreshTriggers: refreshTriggers,
      excludeWidthClasses: excludeWidthClasses,
      onlyWidthClasses: onlyWidthClasses
    )
  }
}

// MARK: - Parent before the athlete joins

extension DashboardView {
  fileprivate enum DayOneSheet: String, Identifiable {
    case coach, event
    var id: String { rawValue }
  }

  fileprivate func switchFamily(to familyId: String) {
    Task { await familyManager.switchFamily(to: familyId) }
  }

  private var dayOnePhase: ParentDayOneCard.Phase {
    .resolve(
      stats: viewModel.stats, statsFailed: viewModel.statsLoadFailed,
      isAthleteLoaded: pendingAthleteViewModel.isLoaded,
      isInviteSettled: pendingAthleteViewModel.invitation(for: viewModel.actingUserId) != nil
        || !featureFlags.isEnabled(.familyInvites))
  }

  @ViewBuilder
  fileprivate var parentDayOneCard: some View {
    let pending = pendingAthleteViewModel
    let invitation = pending.invitation(for: viewModel.actingUserId)
    ParentDayOneCard(
      phase: dayOnePhase,
      athleteFirstName: pending.athleteFirstName,
      favoriteSchoolName: pending.favoriteSchoolName,
      invite: invitation.map {
        .init(
          email: $0.invitedEmail, isExpired: $0.isExpired, canResend: $0.invitedBy == viewModel.actingUserId,
          isResending: pending.isResending, outcome: pending.resendOutcome)
      },
      athleteSteps: pending.steps,
      athleteStepsHeading: pending.heading,
      athleteStepsNote: pending.note,
      onOpen: openDayOne,
      onResend: {
        Task {
          await pending.resendInvite()
          // An invite the athlete has just accepted can't be resent.
          if case .failed = pending.resendOutcome { await familyManager.loadFamilyData(forceFresh: true) }
        }
      },
      onRetry: { Task { await reloadDayOne() } }
    )
  }

  private func openDayOne(_ step: ParentDayOne.Step) {
    switch step {
    case .school, .anotherSchool: showAddSchool = true
    case .invite:
      // A parent can be in several families, and the invite must go to the one on screen.
      parentOnboardingWizardViewModel = ParentOnboardingWizardViewModel(familyUnitId: familyManager.familyUnitId)
      showParentWizard = true
    case .coach: dayOneSheet = .coach
    case .event: dayOneSheet = .event
    }
  }

  private func reloadDayOne() async {
    async let dashboard: Void = refreshTriggers.actionCompleted()
    async let pending: Void = reloadPendingAthleteIfShown()
    _ = await (dashboard, pending)
  }
}

// MARK: - Next up

extension DashboardView {
  fileprivate enum NextUpSheet: String, Identifiable {
    case logInteraction, videoLinks, playerDetails
    var id: String { rawValue }
  }

  fileprivate var nextUpContent: NextUpContent {
    NextUpContent(.init(
      suggestions: viewModel.suggestions,
      suggestionsLoad: viewModel.suggestionsLoad,
      tasks: timelineViewModel.nextSteps,
      tasksLoad: timelineViewModel.nextStepsLoad,
      progress: nuxProgressManager.progress,
      isProgressLoaded: nuxProgressManager.isLoaded,
      schoolCount: viewModel.stats?.schoolCount,
      coachCount: viewModel.stats?.coachCount,
      countsFailed: viewModel.statsLoadFailed,
      isParent: familyManager.currentMember?.isParent == true,
      athleteFullName: familyManager.selectedAthlete?.user?.fullName
    ))
  }

  /// `loadedAt` makes an unchanged list count as fresh again after each load.
  fileprivate struct WidgetPublication: Equatable {
    let update: NextUpWidgetUpdate
    let loadedAt: Date?
  }

  fileprivate var widgetPublication: WidgetPublication {
    WidgetPublication(
      update: NextUpWidgetUpdate(
        content: nextUpContent,
        isShown: !showsPendingAthleteCard,
        isSetupUnread: nuxProgressManager.didLoadFail || (viewModel.statsLoadFailed && viewModel.stats == nil),
        queuedCount: viewModel.suggestionsPendingCount,
        isParent: familyManager.currentMember?.isParent == true,
        athleteFullName: familyManager.selectedAthlete?.user?.fullName,
        schoolName: { viewModel.schoolNames[$0] }),
      loadedAt: viewModel.lastLoadedAt)
  }

  @ViewBuilder
  fileprivate var nextUpCard: some View {
    NextUpCard(
      summary: timelineViewModel.summaryCard,
      content: nextUpContent,
      queuedCount: viewModel.suggestionsPendingCount,
      isReleasing: viewModel.isReleasingSuggestions,
      releaseFailed: viewModel.releaseSuggestionsFailed,
      parentViewingAthleteName: viewModel.isViewingAthlete ? viewModel.selectedAthleteName : nil,
      isParent: authManager.user?.role == .parent,
      showsIntro: nuxProgressManager.showsYearPlanIntro,
      actions: .init(
        openItem: { openNextUp($0.destination) },
        dismiss: { suggestion in Task { await viewModel.dismissSuggestion(suggestion.id) } },
        complete: { suggestion in Task { await viewModel.completeSuggestion(suggestion.id) } },
        releaseQueued: { Task { await viewModel.releaseQueuedSuggestions() } },
        retry: {
          Task {
            async let suggestions: Void = viewModel.fetchSuggestions()
            async let timeline: Void = loadTimelineSummaryIfShown()
            _ = await (suggestions, timeline)
          }
        },
        hideSetup: { nuxProgressManager.dismissChecklist() },
        showSetup: { nuxProgressManager.resumeChecklist() },
        viewTimeline: { openMoreSection(.timeline) },
        openPace: { openNextUp($0.nextUpDestination) },
        addGraduationYear: { nextUpSheet = .playerDetails },
        dismissIntro: { nuxProgressManager.dismissPrompt(YearPlanIntro.promptKey) }
      )
    )
    .id(viewModel.nextUpOwnerId)
    .sheet(item: $nextUpSheet, onDismiss: { Task { await nextUpSheetClosed() } }, content: { sheet in
      switch sheet {
      case .logInteraction:
        ActionItemAddInteractionSheet(familyUnitId: viewModel.currentFamilyUnitId, userId: viewModel.actingUserId)
      case .videoLinks:
        ActionItemVideoLinksSheet(userId: viewModel.actingUserId, familyUnitId: viewModel.currentFamilyUnitId)
      case .playerDetails: PlayerDetailsSheet()
      }
    })
  }

  /// Any of them can change the steps or the school year, not only the dashboard's own numbers.
  private func nextUpSheetClosed() async {
    async let dashboard: Void = refreshTriggers.actionCompleted()
    async let timeline: Void = loadTimelineSummaryIfShown()
    _ = await (dashboard, timeline)
  }

  private func openNextUp(_ destination: NextUpDestination) {
    switch destination {
    case .addSchool: showAddSchool = true
    case .coaches: switchTab(.coaches)
    case .settings: openMoreSection(.settings)
    case .timeline: openMoreSection(.timeline)
    case .events: openCalendar(.events)
    // Both sheets hang on the Next up card, which a parent doesn't have until the athlete joins.
    case .logInteraction: if !showsPendingAthleteCard { nextUpSheet = .logInteraction }
    case .videoLinks: if !showsPendingAthleteCard { nextUpSheet = .videoLinks }
    }
  }
}

// MARK: - Dashboard Sub-views

private struct DashboardHeaderSection: View {
  let isEmpty: Bool
  let userFirstName: String

  var body: some View {
    Text(isEmpty
      ? String(localized: "Welcome, \(userFirstName)!")
      : String(localized: "Welcome back, \(userFirstName)!"))
      .font(.brand(.title2))
      .bold()
      .accessibilityAddTraits(.isHeader)
      .frame(maxWidth: .infinity, alignment: .leading)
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
