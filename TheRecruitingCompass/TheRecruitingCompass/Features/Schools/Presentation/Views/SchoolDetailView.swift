import SwiftUI

struct SchoolDetailView: View {
  let schoolId: String

  @State private var viewModel: SchoolDetailViewModel
  @Environment(FamilyManager.self) private var familyManager
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.filterCoachesBySchool) private var filterCoachesBySchool
  @State private var navigationDestination: NavigationDestination?
  @State private var showHomeLocationSheet = false
  @State private var awaitingFavoriteChange = false
  @State private var showAdvanceToast = false
  @State private var advanceToastMessage: String?
  @State private var quickCommunicationContext: QuickCommunicationContext?
  @State private var showCoachPickerForQuickComm = false
  @State private var coachTextReply = CoachTextReplyLaunch()
  @State private var showAddCoach = false
  @State private var areaCoach: AreaCoachViewModel
  @State private var shareCardViewModel: ShareCardViewModel?
  @State private var realtimeService: SchoolDetailRealtimeService?
  @State private var isPushSettled = false
  @State private var showAthleteDetails = false
  #if DEBUG
  /// Test seam: stands in for the editor, which reads and writes the real account.
  private var athleteDetailsStub: AnyView?
  #endif
  private let preferenceService: any PreferenceManaging = PreferenceServiceImpl(supabaseManager: .shared)

  init(schoolId: String) {
    self.schoolId = schoolId
    let viewModel = SchoolsFactory.makeDetailViewModel(schoolId: schoolId)
    _viewModel = State(initialValue: viewModel)
    _areaCoach = State(initialValue: AreaCoachViewModel(writeGate: viewModel.writeGate))
  }

  private enum NavigationDestination: Hashable {
    case addInteraction(schoolId: String)
    case coachDetail(coachId: String)
  }

  var body: some View {
    Group {
      if viewModel.school == nil, let error = viewModel.errorMessage {
        ScrollView {
          InlineErrorView(message: error)
            .padding(.top, 100)
        }
      } else {
        SkeletonReveal(isLoading: PushSettle.gate(viewModel.school, isSettled: isPushSettled) == nil) {
          DetailSkeleton(label: String(localized: "Loading school details"))
        } content: {
          if let school = viewModel.school {
            detailContent(school: school)
          }
        }
      }
    }
    .navigationTitle("School details")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar(.hidden, for: .tabBar)
    .toolbar {
      ToolbarItem(placement: .principal) {
        SaveStatusView(status: viewModel.saveStatus)
      }
      if PushSettle.gate(viewModel.school, isSettled: isPushSettled) != nil {
        ToolbarItem(placement: .primaryAction) {
          Button {
            awaitingFavoriteChange = true
            Task { await viewModel.toggleFavorite() }
          } label: {
            LiquidStarIcon(isFavorite: viewModel.school?.isFavorite ?? false)
          }
          .favoriteChangeFeedback(isFavorite: viewModel.school?.isFavorite ?? false, awaitingChange: $awaitingFavoriteChange)
          .accessibilityAddTraits((viewModel.school?.isFavorite ?? false) ? .isSelected : [])
          .accessibilityLabel((viewModel.school?.isFavorite ?? false) ? String(localized: "Unfavorite") : String(localized: "Favorite"))
          .accessibilityIdentifier("favorite-button")
        }
      }
    }

    .refreshableToCompletion {
      await viewModel.loadSchool()
      await viewModel.recruitingPeriod.load(periodAthleteSource)
    }
    .writeGated(by: viewModel.writeGate)
    .onPushSettled($isPushSettled)
    .task {
      await viewModel.loadSchool()
      await viewModel.loadHomeLocation()
      await subscribeRealtime()
    }
    .onDisappear {
      let service = realtimeService
      realtimeService = nil
      Task { await service?.unsubscribe() }
    }
    .alert("Error", isPresented: $viewModel.isShowingErrorAlert, presenting: viewModel.errorMessage) { _ in
    } message: { message in
      Text(message)
    }
    .errorAlert($viewModel.deleteErrorMessage)
    .confirmationDialog(
      "Delete school?",
      isPresented: $viewModel.showDeleteConfirmation,
      titleVisibility: .visible
    ) {
      Button("Delete", role: .destructive) {
        Task { if await viewModel.deleteSchool() { dismiss() } }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("This will permanently delete the school and all related data. This action cannot be undone.")
    }
    .sheet(isPresented: $showHomeLocationSheet, onDismiss: {
      Task { await viewModel.loadHomeLocation() }
    }) {
      NavigationStack {
        HomeLocationView(preferenceService: preferenceService)
      }
    }
    .sheet(isPresented: Binding(
      get: { !viewModel.enrichMatches.isEmpty },
      set: { if !$0 { viewModel.enrichMatches = [] } }
    )) {
      SchoolMatchChooserSheet(
        matches: viewModel.enrichMatches,
        onSelect: { match in Task { await viewModel.confirmEnrich(match) } },
        onCancel: { viewModel.enrichMatches = [] }
      )
    }
  }

  private func subscribeRealtime() async {
    guard realtimeService == nil else { return }
    let service = SchoolDetailRealtimeService()
    realtimeService = service
    do {
      try await service.subscribe(schoolId: schoolId) { [viewModel] in
        Task { await viewModel.loadSchool() }
      }
    } catch {
      // Non-fatal — page still works with pull-to-refresh
    }
  }

  @ViewBuilder
  private func detailContent(school: School) -> some View {
    AdaptiveDetailLayout(sidebarPlacement: .trailing) {
      VStack(spacing: 24) {
        headerSection(school: school)
        Divider()
        areaCoachSection(school: school)
        recruitingPeriodSection(school: school)
        mapSection(school: school)
        contactSocialSection(school: school)
        collegeDataSection(school: school)
        questionnaireToggle(school: school)
        coachingPhilosophySection(school: school)
        prosConsSection(school: school)
        outreachNotesSection(school: school)
        notesSection
        SchoolEventsSection(schoolId: school.id)
        documentsSection(school: school)
        statusHistorySection
        deleteButton
      }
    } sidebar: {
      sidebar(school: school)
    } compact: {
      VStack(spacing: 24) {
        headerSection(school: school)
        Divider()
        areaCoachSection(school: school)
        recruitingPeriodSection(school: school)
        statusSection(school: school)
        mapSection(school: school)
        contactSocialSection(school: school)
        collegeDataSection(school: school)
        quickActionsSection(school: school)
        coachesSection(school: school)
        questionnaireToggle(school: school)
        outreachNotesSection(school: school)
        schoolFitSection
        prosConsSection(school: school)
        notesSection
        coachingPhilosophySection(school: school)
        SchoolEventsSection(schoolId: school.id)
        documentsSection(school: school)
        attributionSection(school: school)
        statusHistorySection
        deleteButton
      }
    }
    .sensoryFeedback(.success, trigger: viewModel.hapticSuccessTrigger)
    .sheet(isPresented: $viewModel.isEditingCoachingPhilosophy) {
      SchoolCoachingPhilosophySheet(
        philosophy: $viewModel.editedCoachingPhilosophy,
        onSave: { await viewModel.saveCoachingPhilosophy() },
        onCancel: { viewModel.cancelEditingCoachingPhilosophy() },
        isSaving: viewModel.isSavingCoachingPhilosophy
      )
      .errorAlert($viewModel.errorMessage)
    }
    .navigationDestination(item: $navigationDestination) { destination in
      switch destination {
      case .coachDetail(let coachId):
        CoachDetailView(
          coachId: coachId,
          allCoaches: viewModel.coaches,
          allSchools: [school]
        )
      case .addInteraction:
        if let familyUnitId = familyManager.familyUnitId, let userId = viewModel.currentUserId {
          AddInteractionView(
            interactionsService: InteractionsServiceImpl(supabaseManager: .shared),
            familyUnitId: familyUnitId,
            userId: userId,
            onLogged: { message in
              // Refresh so the status stepper reflects the auto-advance, and
              // confirm it with a toast.
              Task { await viewModel.loadSchool() }
              if let message {
                advanceToastMessage = message
                showAdvanceToast = true
              }
            }
          )
        } else {
          ContentUnavailableView("Sign in required", systemImage: "person.crop.circle.badge.xmark")
        }
      }
    }
    .sheet(isPresented: $viewModel.isEditingBasicInfo) {
      SchoolBasicInfoSheet(
        info: $viewModel.editedBasicInfo,
        onSave: { await viewModel.saveBasicInfo() },
        onCancel: { viewModel.cancelEditingBasicInfo() },
        isSaving: viewModel.isSavingBasicInfo
      )
      .errorAlert($viewModel.errorMessage)
    }
    .toast(
      isShowing: $showAdvanceToast,
      message: $advanceToastMessage,
      type: .success,
      duration: 3.0
    )
    .sheet(
      isPresented: $showAthleteDetails,
      onDismiss: { Task { await viewModel.recruitingPeriod.load(periodAthleteSource) } },
      content: { athleteDetailsSheet }
    )
    // A message sent from here changes what the area coach card suggests.
    .sheet(
      item: $quickCommunicationContext,
      onDismiss: { Task { await areaCoach.loadContacts(schoolId: schoolId) } },
      content: { QuickCommunicationView(context: $0) }
    )
    .coachTextReply($coachTextReply, coaches: viewModel.coaches, schoolName: school.name)
    .confirmationDialog("Select coach", isPresented: $showCoachPickerForQuickComm) {
      ForEach(viewModel.coaches) { coach in
        Button(coach.fullName) {
          quickCommunicationContext = QuickCommunicationContext(
            coach: coach,
            schoolName: viewModel.school?.name
          )
        }
      }
    }
    .sheet(item: $shareCardViewModel) { shareViewModel in
      ShareCardSheet(viewModel: shareViewModel)
    }
    // Like the web school page's inline add-coach form: saving closes the sheet and the new
    // coach appears in this school's coaches panel.
    .sheet(
      isPresented: $showAddCoach,
      onDismiss: { Task { await viewModel.loadCoaches() } },
      content: {
        NavigationStack {
          AddCoachView(
            coachesService: CoachesServiceImpl(supabaseManager: .shared),
            familyUnitId: familyManager.resolvedFamilyUnitId,
            userId: viewModel.currentUserId ?? "",
            navigationPath: .constant(NavigationPath()),
            preselectedSchoolId: schoolId,
            onSaved: { _ in showAddCoach = false }
          )
        }
      }
    )
  }

  // MARK: - Sections (shared between the iPad two-column layout and the
  // single-column iPhone order)

  @ViewBuilder
  private func headerSection(school: School) -> some View {
    VStack(spacing: 0) {
      SchoolDetailHeader(
        school: school,
        onToggleFavorite: {
          Task { await viewModel.toggleFavorite() }
        }
      )
      if let kind = ShareCardKind(statusRawValue: school.status) {
        ShareCardEntryRow(kind: kind) { shareCardViewModel = makeShareCardViewModel(kind: kind, school: school) }
      }
    }
  }

  @ViewBuilder
  private var athleteDetailsSheet: some View {
    #if DEBUG
    if let athleteDetailsStub {
      athleteDetailsStub
    } else {
      PlayerDetailsSheet()
    }
    #else
    PlayerDetailsSheet()
    #endif
  }

  private var periodAthleteSource: PeriodAthleteSource {
    let user = AuthManager.shared.user
    return .resolve(
      role: user?.role, ownId: user?.id, selectedAthleteUserId: familyManager.selectedAthlete?.userId,
      membership: familyManager.membership, didFamilyReadFail: familyManager.didLastReadFail)
  }

  private func areaCoachSection(school: School) -> some View {
    SchoolAreaCoachSection(
      school: school, viewModel: viewModel, model: areaCoach,
      onOpenCoach: { navigationDestination = .coachDetail(coachId: $0) },
      onAddCoach: { showAddCoach = true },
      onMessage: { quickCommunicationContext = QuickCommunicationContext(coach: $0, schoolName: school.name) })
  }

  @ViewBuilder
  private func recruitingPeriodSection(school: School) -> some View {
    RecruitingPeriodCard(
      model: viewModel.recruitingPeriod,
      source: periodAthleteSource,
      division: school.division,
      onRetry: {
        if periodAthleteSource == .unreadable { await familyManager.loadFamilyData(forceFresh: true) }
      },
      onUpdateDetails: { showAthleteDetails = true }
    )
  }

  private func makeShareCardViewModel(kind: ShareCardKind, school: School) -> ShareCardViewModel {
    let user = AuthManager.shared.user
    let selected = familyManager.selectedAthlete
    return ShareCardViewModel(
      kind: kind,
      schoolName: school.name,
      logoUrl: school.faviconUrl,
      athleteName: ShareCardAthleteName.resolve(
        role: user?.role, ownName: user?.fullName, selectedAthleteName: selected?.user?.fullName),
      athleteUserId: ShareCardAthleteName.userId(
        role: user?.role, ownId: user?.id, selectedAthleteUserId: selected?.userId),
      preferenceService: preferenceService
    )
  }

  @ViewBuilder
  private func statusSection(school: School) -> some View {
    SchoolRecruitingStatusAndTierSection(
      currentStatus: SchoolStatus(rawValue: school.status) ?? .unknown,
      isUpdatingStatus: viewModel.isUpdatingStatus,
      onStatusChange: { await viewModel.updateStatus(to: $0) }
    )
  }

  @ViewBuilder
  private func mapSection(school: School) -> some View {
    SchoolMapView(
      school: school,
      homeLocation: viewModel.homeCoordinate,
      onSetHomeLocation: { showHomeLocationSheet = true }
    )
  }

  @ViewBuilder
  private func contactSocialSection(school: School) -> some View {
    SchoolBasicInfoDisplaySection(
      school: school,
      onEdit: { viewModel.startEditingBasicInfo() }
    )
  }

  @ViewBuilder
  private func collegeDataSection(school: School) -> some View {
    CollegeDataSection(
      school: school,
      isLookingUp: viewModel.isLookingUpCollegeData,
      lookupError: viewModel.collegeDataError,
      onLookup: { await viewModel.lookupCollegeData() },
      scholarshipLine: viewModel.scholarshipLine
    )
  }

  private func onQuickComm(school: School) {
    switch QuickCommEntry.resolve(coaches: viewModel.coaches, flags: featureFlags) {
    case .none:
      break
    case .direct(let coach):
      quickCommunicationContext = QuickCommunicationContext(coach: coach, schoolName: school.name)
    case .pickCoach:
      showCoachPickerForQuickComm = true
    }
  }

  @ViewBuilder
  private func quickActionsSection(school: School) -> some View {
    SchoolQuickActions(
      onLogInteraction: { navigationDestination = .addInteraction(schoolId: schoolId) },
      onQuickComm: { onQuickComm(school: school) },
      onManageCoaches: { filterCoachesBySchool(schoolId) },
      coachCount: viewModel.coaches.count
    )
    CoachTextReplyEntry(coaches: viewModel.coaches, schoolName: school.name, launch: $coachTextReply)
  }

  @ViewBuilder
  private func coachesSection(school: School) -> some View {
    SchoolCoachesPanel(
      coaches: viewModel.coaches,
      isLoading: viewModel.isLoadingCoaches,
      onSeeAll: { filterCoachesBySchool(schoolId) },
      onAddCoach: { showAddCoach = true },
      onSelectCoach: { coachId in navigationDestination = .coachDetail(coachId: coachId) },
      schoolName: school.name,
      areaCoachId: school.areaCoachId,
      onQuickCommunication: { context in quickCommunicationContext = context }
    )
  }

  @ViewBuilder
  private func questionnaireToggle(school: School) -> some View {
    // Gates the completion line in outreach.
    Toggle(isOn: Binding(
      get: { school.questionnaireCompleted },
      set: { newValue in Task { await viewModel.setQuestionnaireCompleted(newValue) } }
    )) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Recruiting questionnaire completed")
          .font(.brand(.subheadline))
          .fontWeight(.medium)
        Text("Enables the \"I've completed your recruiting questionnaire\" line in coach outreach for this school.")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
    .accessibilityLabel(String(localized: "Recruiting questionnaire completed"))
  }

  @ViewBuilder
  private func outreachNotesSection(school: School) -> some View {
    // Coach-outreach answers — reused to prefill Quick Comm ({{programNote}} / {{rosterNeedNote}} / {{fitReason}}).
    SchoolNotesSection(
      title: String(localized: "Why this program"),
      notes: $viewModel.editedWhyProgram,
      onBlur: { await viewModel.saveOutreachNotes() }
    )
    SchoolNotesSection(
      title: String(localized: "What they need at your position"),
      notes: $viewModel.editedRosterNeed,
      onBlur: { await viewModel.saveOutreachNotes() }
    )
    SchoolNotesSection(
      title: String(localized: "Why it fits you"),
      notes: $viewModel.editedFitReason,
      onBlur: { await viewModel.saveOutreachNotes() }
    )
  }

  @ViewBuilder
  private var schoolFitSection: some View {
    SchoolFitSection(
      personalFit: viewModel.personalFit,
      academicFit: viewModel.academicFit,
      isEnriching: viewModel.isEnriching,
      enrichError: viewModel.enrichError,
      onLookup: { Task { await viewModel.lookupAcademicData() } }
    )
  }

  @ViewBuilder
  private func prosConsSection(school: School) -> some View {
    SchoolProsConsSection(
      pros: school.pros,
      cons: school.cons,
      newPro: $viewModel.newPro,
      newCon: $viewModel.newCon,
      onAddPro: { await viewModel.addPro() },
      onRemovePro: { index in await viewModel.removePro(at: index) },
      onAddCon: { await viewModel.addCon() },
      onRemoveCon: { index in await viewModel.removeCon(at: index) },
      isAddingPro: viewModel.isAddingPro,
      isAddingCon: viewModel.isAddingCon
    )
  }

  @ViewBuilder
  private var notesSection: some View {
    SchoolNotesSection(
      title: String(localized: "Notes"),
      notes: $viewModel.editedNotes,
      onBlur: { await viewModel.saveNotes() }
    )
  }

  @ViewBuilder
  private func coachingPhilosophySection(school: School) -> some View {
    SchoolCoachingPhilosophySection(
      philosophy: EditableCoachingPhilosophy.from(school: school),
      onEdit: { viewModel.startEditingCoachingPhilosophy() }
    )
  }

  @ViewBuilder
  private func documentsSection(school: School) -> some View {
    SchoolDocumentsSection(schoolId: school.id)
  }

  @ViewBuilder
  private func attributionSection(school: School) -> some View {
    SchoolAttributionSection(
      createdBy: school.createdBy,
      createdAt: school.createdAt,
      updatedBy: school.updatedBy,
      updatedAt: school.updatedAt
    )
  }

  @ViewBuilder
  private var statusHistorySection: some View {
    SchoolStatusHistorySection(history: viewModel.statusHistory)
  }

  @ViewBuilder
  private var deleteButton: some View {
    Button(role: .destructive) {
      viewModel.confirmDelete()
    } label: {
      Label("Delete school", systemImage: "trash")
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color.errorRed.opacity(0.1))
        .foregroundStyle(Color.errorRed)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
    .accessibilityIdentifier("delete-school-button")
    .accessibilityLabel(String(localized: "Delete school"))
    .accessibilityHint("Permanently remove this school and all related data")
  }

  @ViewBuilder
  private func sidebar(school: School) -> some View {
    SchoolDetailSidebar(
      school: school,
      viewModel: viewModel,
      onLogInteraction: { navigationDestination = .addInteraction(schoolId: schoolId) },
      onQuickComm: { onQuickComm(school: school) },
      onManageCoaches: { filterCoachesBySchool(schoolId) },
      onAddCoach: { showAddCoach = true },
      onSelectCoach: { coachId in navigationDestination = .coachDetail(coachId: coachId) },
      onQuickCommunication: { context in quickCommunicationContext = context },
      coachCount: viewModel.coaches.count,
      coachTextReply: $coachTextReply
    )
  }
}

#if DEBUG
extension SchoolDetailView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(
    schoolId: String, viewModel: SchoolDetailViewModel, athleteDetailsStub: AnyView? = nil,
    areaCoachViewModel: AreaCoachViewModel? = nil
  ) {
    self.init(schoolId: schoolId)
    _viewModel = State(initialValue: viewModel)
    _areaCoach = State(initialValue: areaCoachViewModel ?? AreaCoachViewModel(writeGate: viewModel.writeGate))
    self.athleteDetailsStub = athleteDetailsStub
  }
}
#endif

#Preview {
  NavigationStack {
    SchoolDetailView(schoolId: "preview-school-1")
  }
}
