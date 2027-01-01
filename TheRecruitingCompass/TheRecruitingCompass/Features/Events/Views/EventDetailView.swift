import SwiftUI

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

struct EventDetailView: View {
  private enum Layout {
    static let toastHorizontalPadding: CGFloat = 16
    static let toastVerticalPadding: CGFloat = 10
    static let toastBottomPadding: CGFloat = 20
    static let toastDismissDelay: Duration = .seconds(2)
    static let errorSpacing: CGFloat = 16
  }

  @State private var viewModel: EventDetailViewModel
  @State private var isPushSettled = false
  @State private var isShowingWorthIt = false
  @State private var isShowingSchools = false
  @State private var periodNote = PeriodNoteViewModel()
  @AccessibilityFocusState private var isAtCoaches: Bool
  private let worthItService: (any WorthItManaging)?
  @Environment(\.dismiss) private var dismiss

  @MainActor
  init(
    eventId: String,
    eventsService: EventsManaging? = nil,
    stepsService: (any EventStepsManaging)? = nil,
    worthItService: (any WorthItManaging)? = nil,
    familyManager: FamilyManager? = nil,
    authManager: (any AuthManaging)? = nil
  ) {
    self.worthItService = worthItService
    _viewModel = State(initialValue: EventDetailViewModel(
      eventsService: eventsService,
      stepsService: stepsService,
      familyManager: familyManager,
      authManager: authManager,
      eventId: eventId
    ))
  }

  // MARK: - Body

  var body: some View {
    Group {
      if viewModel.event == nil && viewModel.isNotFound {
        notFoundView
      } else if let errorMessage = viewModel.errorMessage, viewModel.event == nil {
        errorState(message: errorMessage)
      } else if viewModel.event == nil && !viewModel.isLoading && isPushSettled {
        loadingOrEmptyState
      } else {
        SkeletonReveal(isLoading: PushSettle.gate(viewModel.event, isSettled: isPushSettled) == nil) {
          DetailSkeleton(label: String(localized: "Loading event details"))
        } content: {
          if let event = viewModel.event {
            eventContent(event)
          }
        }
      }
    }
    .navigationTitle(PushSettle.gate(viewModel.event, isSettled: isPushSettled)?.name ?? "Event")
    .navigationBarTitleDisplayMode(.inline)
    .onPushSettled($isPushSettled)
    .writeGated(by: viewModel.writeGate)
    .toolbar { toolbarMenu }
    .toolbar(.hidden, for: .tabBar)
    .task { await viewModel.loadAll() }
    .loadsPeriodNote(periodNote, schoolId: viewModel.event?.schoolId)
    .sheet(isPresented: $viewModel.showEditSheet) {
      EditEventSheet(
        editData: $viewModel.editData,
        schoolNames: viewModel.coachesState == .ready ? viewModel.schoolNames : nil,
        savedSchoolId: viewModel.event?.schoolId,
        isSaving: viewModel.isSaving,
        onSave: { Task { await viewModel.updateEvent() } },
        onCancel: { viewModel.showEditSheet = false }
      )
      .errorAlert($viewModel.errorMessage)
    }
    .sheet(isPresented: $viewModel.showQuickLogSheet) {
      QuickLogInteractionSheet(
        data: $viewModel.interactionData,
        coach: viewModel.interactionCoach,
        coaches: viewModel.schoolCoaches,
        isSubmitting: viewModel.isLoggingInteraction,
        onSave: { Task { await viewModel.logInteraction() } },
        onCancel: { viewModel.showQuickLogSheet = false }
      )
      .errorAlert($viewModel.errorMessage)
    }
    .sheet(item: $viewModel.newCoachSchool) { school in
      NavigationStack {
        AddCoachView(
          coachesService: CoachesServiceImpl(supabaseManager: .shared), familyUnitId: viewModel.familyUnitId,
          userId: viewModel.authManager.user?.id ?? "", navigationPath: .constant(NavigationPath()), preselectedSchoolId: school.id,
          onSaved: { coach in Task { await viewModel.addCreatedCoach(coach) } })
      }
    }
    .sheet(isPresented: $isShowingWorthIt) {
      if let event = viewModel.event {
        WorthItSheet(event: event, service: worthItService) { viewModel.showSuccess(String(localized: "Answers saved")) }
      }
    }
    .sheet(item: $viewModel.followUp) { context in
      QuickCommunicationView(context: context) { Task { await viewModel.loadMeetings() } }
    }
    .navigationDestination(isPresented: $isShowingSchools) {
      if let event = viewModel.event { EventSchoolsView(event: event) }
    }
    .confirmationDialog("Delete event", isPresented: $viewModel.showDeleteConfirmation, titleVisibility: .visible) {
      Button("Delete", role: .destructive) { Task { await viewModel.deleteEvent() } }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Are you sure you want to delete this event? This action cannot be undone.")
    }
    .alert("Error", isPresented: .init(
      get: {
        viewModel.errorMessage != nil && viewModel.event != nil && !viewModel.showEditSheet && !viewModel.showQuickLogSheet
      },
      set: { if !$0 { viewModel.errorMessage = nil } }
    ), presenting: viewModel.errorMessage) { _ in
      Button("Retry") { Task { await viewModel.loadAll() } }
      Button("Got it", role: .cancel) { viewModel.errorMessage = nil }
    } message: { error in
      Text(error)
    }
    .onChange(of: viewModel.shouldDismiss) { _, shouldDismiss in
      if shouldDismiss { dismiss() }
    }
    .overlay(alignment: .bottom) {
      if viewModel.showSuccessToast, let message = viewModel.successMessage {
        successToast(message)
      }
    }
    .sheet(item: Bindable(viewModel).exportFileURL) { url in
      ActivityShareSheet(activityItems: [url])
        .onDisappear { viewModel.cleanupExport(url: url) }
    }
    .sensoryFeedback(.success, trigger: viewModel.hapticSuccessTrigger)
    .sensoryFeedback(.error, trigger: viewModel.hapticErrorTrigger)
    .sensoryFeedback(.warning, trigger: viewModel.hapticWarningTrigger)
  }

  /// Shown when event is nil but not loading/error/notFound (e.g. after task cancellation).
  @ViewBuilder
  private var loadingOrEmptyState: some View {
    VStack(spacing: Layout.errorSpacing) {
      Text("Couldn't load this event.")
      Button("Retry") { Task { await viewModel.loadAll() } }
        .buttonStyle(.bordered)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  // MARK: - Not Found

  @ViewBuilder
  private var notFoundView: some View {
    VStack(spacing: Layout.errorSpacing) {
      Image(systemName: "calendar.badge.exclamationmark")
        .font(.brand(.largeTitle))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
      Text("Event not found")
        .font(.brand(.headline))
        .foregroundStyle(.secondary)
      Button("Go back") {
        dismiss()
      }
      .buttonStyle(.bordered)
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  // MARK: - Toolbar

  @ToolbarContentBuilder
  private var toolbarMenu: some ToolbarContent {
    // The menu depends on the loaded event; adding it mid-push would rebuild the bar during the zoom.
    if PushSettle.gate(viewModel.event, isSettled: isPushSettled) != nil {
      ToolbarItemGroup(placement: .primaryAction) {
        Menu {
          if viewModel.event?.attended != true {
            Button(action: { Task { await viewModel.markAsAttended() } }) {
              Label("Mark as attended", systemImage: "checkmark.circle")
            }
          }
          Button(action: { viewModel.openEditForm() }) {
            Label("Edit event", systemImage: "pencil")
          }
          if viewModel.canLogInteraction {
            Button(action: { viewModel.startQuickLog() }) {
              Label("Log interaction", systemImage: "bubble.left.and.text.bubble.right")
            }
          }
          Button(action: { viewModel.startAddMetric() }) {
            Label("Add metric", systemImage: "chart.bar")
          }
          Divider()
          Button(role: .destructive, action: { viewModel.confirmDelete() }) {
            Label("Delete event", systemImage: "trash")
          }
          .accessibilityHint("Permanently deletes this event")
        } label: {
          Image(systemName: "ellipsis.circle")
            .accessibilityLabel(String(localized: "Event actions"))
        }
      }
    }
  }

  // MARK: - Content

  private func open(_ place: EventStepPlace, in page: ScrollViewProxy) {
    switch place {
    case .schools: isShowingSchools = true
    case .coaches:
      withAnimation { page.scrollTo(CoachesPresentSection.anchor, anchor: .top) }
      isAtCoaches = true
    }
  }

  private func eventContent(_ event: FullEvent) -> some View {
    ScrollViewReader { page in
      eventList(event) { open($0, in: page) }
    }
  }

  private func eventList(_ event: FullEvent, onOpen: @escaping (EventStepPlace) -> Void) -> some View {
    List {
      EventHeaderSection(
        event: event,
        formattedDateRange: viewModel.formattedDateRange,
        formattedCost: viewModel.formattedCost,
        costAccessibilityLabel: viewModel.costAccessibilityLabel
      )
      if let note = periodNote.eventNote(
        schoolId: event.schoolId, type: EventType(rawValue: event.type), start: event.startDate, end: event.endDate) {
        Section {
          PeriodNoteBanner(text: note)
            .listRowInsets(EdgeInsets())
        }
      }
      if event.address != nil || event.city != nil || event.location != nil {
        EventLocationSection(
          event: event,
          formattedLocation: viewModel.formattedLocation,
          hasLocation: viewModel.hasLocation,
          getDirectionsURL: viewModel.getDirectionsURL
        )
      }
      if event.description != nil || event.url != nil {
        EventDetailsSection(event: event)
      }
      if EventSteps.exist(forEventType: event.type) {
        EventStepsSection(event: event, viewModel: viewModel.steps, onOpen: onOpen)
      }
      if WorthIt.isAsked(forEventType: event.type) {
        WorthItSection { isShowingWorthIt = true }
      }
      if EventSchools.hasList(forEventType: event.type) {
        EventSchoolsLinkSection(event: event)
      }
      CoachesPresentSection(event: event, viewModel: viewModel, isFocused: $isAtCoaches)
      if let guide = viewModel.whatToExpect {
        WhatToExpectSection(guide: guide)
      }
      MetricsSectionView(
        metrics: viewModel.shownMetrics,
        total: viewModel.metrics.count,
        showMetricForm: viewModel.showMetricForm,
        newMetricData: $viewModel.newMetricData,
        sport: viewModel.sport,
        isSavingMetric: viewModel.isSavingMetric,
        problem: viewModel.metricProblem,
        onDeleteMetric: { id in await viewModel.deleteMetric(id: id) },
        onSaveMetric: { await viewModel.addMetric() },
        onStartAdd: { viewModel.startAddMetric() },
        onCancelAdd: { viewModel.clearMetricForm() },
        onExport: { viewModel.prepareCSVExport() }
      )
      if event.performanceNotes != nil {
        EventPerformanceSection(event: event)
      }
    }
    .listStyle(.insetGrouped)
    .refreshable { await viewModel.loadAll() }
  }

  // MARK: - Supporting Views

  private func errorState(message: String) -> some View {
    VStack(spacing: Layout.errorSpacing) {
      Image(systemName: "exclamationmark.triangle")
        .font(.brand(.largeTitle)).foregroundStyle(.secondary).accessibilityHidden(true)
      Text(message).multilineTextAlignment(.center)
      Button("Retry") { Task { await viewModel.loadAll() } }.buttonStyle(.bordered)
    }
    .padding()
  }

  private func successToast(_ message: String) -> some View {
    Text(message)
      .font(.brand(.subheadline)).fontWeight(.medium).foregroundStyle(.white)
      .padding(.horizontal, Layout.toastHorizontalPadding)
      .padding(.vertical, Layout.toastVerticalPadding)
      .background(Color.Brand.emerald700, in: Capsule())
      .brandShadowLg()
      .padding(.bottom, Layout.toastBottomPadding)
      .accessibilityAddTraits(.updatesFrequently)
      .transition(.opacity)
      .task {
        try? await Task.sleep(for: Layout.toastDismissDelay)
        withAnimation { viewModel.showSuccessToast = false }
      }
      .accessibilityLabel(message)
  }
}
