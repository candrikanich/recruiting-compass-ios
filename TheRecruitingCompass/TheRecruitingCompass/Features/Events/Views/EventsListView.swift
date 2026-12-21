import SwiftUI

/// Freezes the target user id at the moment the create-event sheet is opened.
/// Presenting via `.sheet(item:)` on this value (instead of gating the sheet
/// body on the live `targetUserId`) keeps the form's `@State` alive across any
/// `authManager`/`familyManager` republish — otherwise a session-token refresh
/// mid-edit rebuilds the form and silently discards everything entered.
private struct CreateEventContext: Identifiable {
  let id = UUID()
  let userId: String
  let familyUnitId: String
}

struct EventsListView: View {
  @Environment(AuthManager.self) private var authManager
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var rowZoomNamespace
  @State private var viewModel = EventsListViewModel()
  @State private var eventToDelete: FullEvent?
  @State private var createEventContext: CreateEventContext?
  @State private var hapticWarningTrigger = 0
  @State private var hapticLightTrigger = 0
  @State private var pendingCreateEventTap = false

  private var showDeleteConfirmation: Binding<Bool> {
    Binding(
      get: { eventToDelete != nil },
      set: { if !$0 { eventToDelete = nil } }
    )
  }

  var body: some View {
    SkeletonReveal(isLoading: viewModel.isLoading && viewModel.events.isEmpty) {
      loadingState
    } content: {
      if viewModel.events.isEmpty {
        emptyState
      } else {
        eventsContent
      }
    }
    .navigationTitle("Events")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(for: EventDestination.self) { destination in
      switch destination {
      case .detail(let eventId):
        EventDetailView(eventId: eventId)
          .navigationTransition(.zoom(sourceID: eventId, in: rowZoomNamespace))
      }
    }
    .writeGated(by: viewModel.writeGate)
    .searchable(text: $viewModel.searchText, prompt: "Search events...")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          presentCreateEvent()
        } label: {
          Image(systemName: "plus")
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Add new event"))
        .accessibilityHint("Opens form to create a new event")
      }
    }
    .task {
      await viewModel.loadEvents()
    }
    .refreshable {
      await viewModel.loadEvents()
    }
    .onChange(of: viewModel.familyUnitId) { oldValue, newValue in
      // familyManager.loadFamilyData() runs unawaited from Dashboard's
      // .task; presentCreateEvent() silently no-ops if familyUnitId is
      // still nil at tap time. Complete a tap that got dropped that way.
      guard oldValue == nil, newValue != nil, pendingCreateEventTap else { return }
      pendingCreateEventTap = false
      presentCreateEvent()
    }
    .alert("Error", isPresented: $viewModel.isShowingErrorAlert, presenting: viewModel.errorMessage) { _ in
      Button("Retry") { Task { await viewModel.loadEvents() } }
      Button("Got it", role: .cancel) { viewModel.errorMessage = nil }
    } message: { error in
      Text(error)
    }
    .sheet(item: $createEventContext) { context in
      NavigationStack {
        CreateEventView(
          eventsService: EventsServiceImpl(),
          userId: context.userId,
          familyUnitId: context.familyUnitId,
          onEventCreated: { _ in
            createEventContext = nil
            Task { await viewModel.loadEvents() }
          }
        )
      }
    }
    .confirmationDialog("Delete event?", isPresented: showDeleteConfirmation, titleVisibility: .visible) {
      if let event = eventToDelete {
        Button("Delete", role: .destructive) {
          hapticWarningTrigger += 1
          Task { await viewModel.deleteEvent(id: event.id) }
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      if let event = eventToDelete {
        Text("Delete \"\(event.name)\"? This cannot be undone.")
      }
    }
    .sensoryFeedback(.warning, trigger: hapticWarningTrigger)
    .sensoryFeedback(.impact(weight: .light), trigger: hapticLightTrigger)
  }

  // MARK: - Create Event Sheet

  /// Resolves the target user id once, here, and freezes it into the sheet's
  /// item so the presented form survives auth/family republishes mid-edit.
  private func presentCreateEvent() {
    guard viewModel.canStartCreateEvent() else { return }
    guard let userId = viewModel.targetUserId,
          let familyUnitId = viewModel.familyUnitId else {
      // Family data may still be loading (see the familyUnitId onChange
      // above) — remember the tap and complete it once it lands.
      pendingCreateEventTap = true
      return
    }
    createEventContext = CreateEventContext(userId: userId, familyUnitId: familyUnitId)
  }

  // MARK: - Content

  @ViewBuilder
  private var eventsContent: some View {
    ScrollViewReader { proxy in
      List {
        if !viewModel.events.isEmpty {
          Section {
            EventAnalyticsCards(analytics: viewModel.analytics)
          }
          .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
          .listRowBackground(Color.clear)
        }

        calendarSection
        filterBar
        sortResultsBar

        if viewModel.filteredEvents.isEmpty {
          noResultsState
        } else {
          if !viewModel.upcomingEvents.isEmpty {
            Section("Upcoming") {
              ForEach(viewModel.upcomingEvents) { event in
                eventRow(event)
                  .id(event.id)
              }
            }
          }

          if !viewModel.pastEvents.isEmpty {
            Section("Past") {
              ForEach(viewModel.pastEvents) { event in
                eventRow(event)
                  .id(event.id)
              }
            }
          }
        }
      }
      .listStyle(.insetGrouped)
      .onChange(of: viewModel.selectedCalendarDate) { _, date in
        guard let date else { return }
        if let id = viewModel.eventsForDate(date).first?.id {
          if reduceMotion {
            proxy.scrollTo(id, anchor: .top)
          } else {
            withAnimation { proxy.scrollTo(id, anchor: .top) }
          }
        }
      }
    }
  }

  // MARK: - Calendar Section

  @ViewBuilder
  private var calendarSection: some View {
    Section {
      EventsCalendarView(
        title: viewModel.currentMonthTitle,
        days: viewModel.calendarDays,
        hasEvent: viewModel.hasEvent(on:),
        isCurrentMonth: viewModel.isCurrentMonth(_:),
        selectedDate: viewModel.selectedCalendarDate,
        onSelectDate: { date in viewModel.selectedCalendarDate = date },
        onPreviousMonth: { viewModel.navigateToPreviousMonth() },
        onNextMonth: { viewModel.navigateToNextMonth() }
      )
      .listRowInsets(EdgeInsets())
      .listRowBackground(Color.clear)
    }
  }

  // MARK: - Filter Bar

  @ViewBuilder
  private var filterBar: some View {
    Section {
      Picker("Type", selection: $viewModel.typeFilter) {
        Text("All types").tag(EventType?.none)
        ForEach(EventType.allCases, id: \.self) { type in
          Text(type.displayName).tag(EventType?.some(type))
        }
      }
      .accessibilityLabel(String(localized: "Filter by event type"))

      Picker("Status", selection: $viewModel.statusFilter) {
        ForEach(StatusFilter.allCases, id: \.self) { status in
          Text(status.displayName).tag(status)
        }
      }
      .accessibilityLabel(String(localized: "Filter by registration status"))

      Picker("Date range", selection: $viewModel.dateRangeFilter) {
        ForEach(DateRangeFilter.allCases, id: \.self) { range in
          Text(range.displayName).tag(range)
        }
      }
      .accessibilityLabel(String(localized: "Filter by date range"))

      if viewModel.hasActiveFilters {
        Button("Clear filters", role: .destructive) {
          viewModel.clearFilters()
        }
        .accessibilityLabel(String(localized: "Clear all active filters"))
      }
    } header: {
      Text("Filters")
    }
  }

  // MARK: - Sort Results Bar

  @ViewBuilder
  private var sortResultsBar: some View {
    Section {
      HStack {
        Text("\(viewModel.filteredEvents.count) result\(viewModel.filteredEvents.count == 1 ? "" : "s")")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        Spacer()
        Picker("Sort", selection: $viewModel.sortBy) {
          ForEach(SortOption.allCases, id: \.self) { option in
            Text(option.displayName).tag(option)
          }
        }
        .pickerStyle(.menu)
        .accessibilityLabel(String(localized: "Sort events"))
      }
    }
  }

  // MARK: - Event Row

  private func eventRow(_ event: FullEvent) -> some View {
    NavigationLink(value: EventDestination.detail(event.id)) {
      EventRowView(event: event)
    }
    .matchedTransitionSource(id: event.id, in: rowZoomNamespace)
    .accessibilityLabel(rowAccessibilityLabel(event))
    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
      Button(role: .destructive) {
        guard viewModel.canStartDeleteEvent() else { return }
        hapticLightTrigger += 1
        eventToDelete = event
      } label: {
        Label("Delete", systemImage: "trash")
      }
    }
  }

  // MARK: - States

  @ViewBuilder
  private var loadingState: some View {
    SkeletonListView(label: String(localized: "Loading events"))
  }

  @ViewBuilder
  private var emptyState: some View {
    EmptyStateView(
      icon: "calendar",
      title: String(localized: "No events yet"),
      message: String(localized: "Create your first event to track camps, showcases, visits, and games."),
      actionTitle: String(localized: "Add your first event"),
      actionHint: String(localized: "Opens the form to create an event")
    ) {
      presentCreateEvent()
    }
    .frame(maxHeight: .infinity)
  }

  @ViewBuilder
  private var noResultsState: some View {
    Section {
      if viewModel.hasActiveFilters && viewModel.searchText.isEmpty {
        ContentUnavailableView {
          Label("No matching events", systemImage: "line.3.horizontal.decrease.circle")
        } description: {
          Text("No events match your current filters.")
        } actions: {
          Button("Clear filters") { viewModel.clearFilters() }
            .buttonStyle(.bordered)
        }
      } else {
        ContentUnavailableView.search(text: viewModel.searchText)
      }
    }
  }

  // MARK: - Helpers

  private func rowAccessibilityLabel(_ event: FullEvent) -> String {
    let type = EventType(rawValue: event.type)?.displayName ?? event.type
    let status = event.attended
      ? String(localized: "Attended")
      : event.registered ? String(localized: "Registered") : String(localized: "Not registered")
    return String(localized: "\(type): \(event.name), \(event.startDate), \(status)")
  }
}

#if DEBUG
extension EventsListView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: EventsListViewModel) {
    self.init()
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
