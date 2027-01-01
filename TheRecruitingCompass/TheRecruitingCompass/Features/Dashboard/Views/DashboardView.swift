import SwiftUI

struct DashboardView: View {
  @State private var viewModel = DashboardViewModel()
  @State private var timelineViewModel = TimelineViewModel()
  @State private var readinessViewModel = ReadinessNextUpViewModel()
  @State private var pendingAthleteViewModel = PendingAthleteViewModel()
  @State private var awayViewModel = AwaySummaryViewModel()
  @State private var parentTipViewModel = ParentTipViewModel()
  @State private var showParentWizard = false
  @State private var parentOnboardingWizardViewModel = ParentOnboardingWizardViewModel()
  @State private var showAddSchool = false
  @State private var realtimeService: DashboardRealtimeService?
  @State private var realtimeDebouncer = RefreshDebouncer()
  @State private var guardianStatusViewModel = GuardianStatusViewModel()
  @State private var emailVerificationBannerViewModel = EmailVerificationBannerViewModel()
  @State private var athleteConfirmationViewModel: AthleteConfirmationViewModel
  @Environment(FamilyManager.self) private var familyManager
  @Environment(AuthManager.self) private var authManager
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @Environment(EntitlementStore.self) private var entitlementStore: EntitlementStore?
  @State private var dismissedFoundingFamilyIds: Set<String> = []
  @Environment(\.openMoreSection) private var openMoreSection
  @Environment(\.openTimelineTask) private var openTimelineTask
  @Environment(\.openCalendar) private var openCalendar
  @Environment(\.switchTab) private var switchTab
  @Binding private var pendingNextUp: NextUpDestination?
  @State private var nextUpSheet: NextUpSheet?
  @State private var formSheet: HomeFormSheet?
  @Environment(\.horizontalSizeClass) private var sizeClass
  private let nuxProgressManager: NuxProgressManager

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
    nuxProgressManager: NuxProgressManager? = nil, athleteConfirmationViewModel: AthleteConfirmationViewModel? = nil,
    pendingNextUp: Binding<NextUpDestination?> = .constant(nil)
  ) {
    self.nuxProgressManager = nuxProgressManager ?? .shared
    _pendingNextUp = pendingNextUp
    _athleteConfirmationViewModel = State(initialValue: athleteConfirmationViewModel ?? AthleteConfirmationViewModel())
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
          guardian: EmailVerificationBannerVisibility.guardian(for: familyManager.currentMember, lookup: guardianStatusViewModel),
          confirmationAsksToVerify: athleteConfirmationViewModel.asksToVerifyEmail
        )

        ScrollView {
          AthleteConfirmationHeaded(viewModel: athleteConfirmationViewModel, emailBanner: emailVerificationBannerViewModel) {
            if sizeClass == .regular {
              dashboardRegularLayout
            } else {
              dashboardCompactLayout
            }
          }
        }
        .refreshable {
          // Independent reads; run together so the spinner lasts as long as the slowest, not the sum.
          async let dashboard: Void = viewModel.refresh()
          async let timeline: Void = loadTimelineSummaryIfShown()
          async let pending: Void = reloadPendingAthleteIfShown()
          async let confirmations: Void = athleteConfirmationViewModel.load()
          async let readiness: Void = loadReadinessIfShown()
          _ = await (dashboard, timeline, pending, confirmations, readiness)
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
      .sheet(item: $formSheet, onDismiss: { Task { await reloadDayOne() } }, content: { sheet in
        switch sheet {
        case .coach(let schoolId):
          NewCoachSheet(
            familyUnitId: viewModel.currentFamilyUnitId, userId: viewModel.actingUserId, schoolId: schoolId)
        case .event:
          if let familyUnitId = viewModel.currentFamilyUnitId {
            NavigationStack {
              CreateEventView(
                eventsService: EventsServiceImpl(),
                userId: viewModel.actingUserId,
                familyUnitId: familyUnitId,
                onEventCreated: { _ in formSheet = nil }
              )
            }
          }
        }
      })
      // Keyed on the athlete: a family reload can select one by itself (an invited player just joined).
      .writeGated(by: viewModel.writeGate)
      .task(id: viewModel.nextUpOwnerId) {
        viewModel.useFeatureFlags(featureFlags)
        await viewModel.loadIfStale()
      }
      .recordsHomeVisits(
        awayViewModel,
        athleteId: familyManager.familyUnitId == nil || showsPendingAthleteCard ? nil : viewModel.nextUpOwnerId)
      .loadsParentTip(parentTipViewModel)
      .task {
        await subscribeRealtime()
      }
      // Keyed on the athlete being viewed, not `selectedAthleteId`: for a player that selection goes from
      // nil to their own member row once the family loads, which is the same athlete and no reason to reload.
      // The summary card is replaced by the pending-athlete card, so it is only read when it will be shown.
      .task(id: TimelineLoadKey(athleteId: timelineViewModel.currentAthleteId, isShown: !showsPendingAthleteCard)) {
        await loadTimelineSummaryIfShown()
      }
      .task(id: TimelineLoadKey(athleteId: viewModel.nextUpOwnerId, isShown: !showsPendingAthleteCard)) {
        await loadReadinessIfShown()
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
      .task(id: setupEvidence) { [setupEvidence, nuxProgressManager] in
        nuxProgressManager.credit(setupEvidence)
      }
      .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
        Task { await viewModel.loadIfStale(after: DashboardViewModel.foregroundFreshnessWindow) }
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
    timelineViewModel.useFeatureFlags(featureFlags)
    await timelineViewModel.loadSummary()
  }

  private func loadReadinessIfShown() async {
    guard !showsPendingAthleteCard else { return }
    await readinessViewModel.load(
      athleteUserId: viewModel.nextUpOwnerId, signedInUserId: authManager.user?.id,
      accessToken: { await authManager.currentAccessToken() })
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

      DashboardCacheNoteView(note: viewModel.cacheNote)

      AwaySummarySection(viewModel: awayViewModel)

      SharedItemsCard()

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

      ParentTipSection(viewModel: parentTipViewModel)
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

  private var setupEvidence: SetupEvidence {
    viewModel.setupEvidence(progress: nuxProgressManager, familyMemberCount: familyManager.familyMembers.count)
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
      coachSchool: pending.coachSchool,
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
    case .coach, .event: formSheet = HomeFormSheet(step, coachSchool: pendingAthleteViewModel.coachSchool)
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
    case logInteraction, videoLinks, metrics, playerDetails
    var id: String { rawValue }

    /// `nil` when the destination isn't one of these sheets.
    init?(_ destination: NextUpDestination) {
      switch destination {
      case .logInteraction: self = .logInteraction
      case .videoLinks: self = .videoLinks
      case .metrics: self = .metrics
      default: return nil
      }
    }
  }

  fileprivate var nextUpContent: NextUpContent {
    viewModel.nextUpContent(
      timeline: timelineViewModel,
      progress: nuxProgressManager,
      readiness: readinessViewModel,
      isParent: familyManager.currentMember?.isParent == true,
      athleteFullName: familyManager.selectedAthlete?.user?.fullName)
  }

  fileprivate var widgetPublication: NextUpWidgetPublication {
    viewModel.widgetPublication(
      content: nextUpContent,
      timeline: timelineViewModel,
      isShown: !showsPendingAthleteCard,
      isParent: familyManager.currentMember?.isParent == true,
      athleteFullName: familyManager.selectedAthlete?.user?.fullName)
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
          let content = nextUpContent
          Task {
            await viewModel.retryNextUp(
              content, progress: nuxProgressManager, userId: authManager.user?.id,
              reloadTimeline: loadTimelineSummaryIfShown)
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
      case .metrics: NavigationStack { PerformanceDashboardView() }
      case .playerDetails: PlayerDetailsSheet()
      }
    })
  }

  /// Any of them can change the steps or the school year, not only the dashboard's own numbers.
  private func nextUpSheetClosed() async {
    async let dashboard: Void = refreshTriggers.actionCompleted()
    async let timeline: Void = loadTimelineSummaryIfShown()
    async let readiness: Void = loadReadinessIfShown()
    _ = await (dashboard, timeline, readiness)
  }

  private func openNextUp(_ destination: NextUpDestination) {
    switch destination {
    case .addSchool: showAddSchool = true
    case .addCoach: formSheet = HomeFormSheet(destination)
    case .coaches: switchTab(.coaches)
    case .settings: openMoreSection(.settings)
    case .timeline: openMoreSection(.timeline)
    case .task(let id): openTimelineTask(id)
    case .events: openCalendar(.events)
    // These sheets hang on the Next up card, which a parent doesn't have until the athlete joins.
    case .logInteraction, .videoLinks, .metrics:
      if !showsPendingAthleteCard { nextUpSheet = NextUpSheet(destination) }
    }
  }
}

#Preview {
  DashboardView()
    .environment(AuthManager.shared)
    .environment(FamilyManager.shared)
}
