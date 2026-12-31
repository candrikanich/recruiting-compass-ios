import SwiftUI

/// The athlete a new event is for, fixed when the form opens. A token refresh mid-edit republishes the auth and family
/// managers; presenting on the live values would rebuild the form and lose what was typed.
private struct CreateEventContext: Identifiable {
  let id = UUID()
  let userId: String
  let familyUnitId: String
}

/// Events and deadlines in one dated list (#893). No NavigationStack of its own: it is pushed inside one.
struct CalendarView: View {
  @Namespace private var rowZoomNamespace
  @State private var viewModel = CalendarViewModel()
  @State private var createEventContext: CreateEventContext?
  @State private var pendingCreateEventTap = false
  @State private var isAddingDeadline = false
  @State private var deadlineToEdit: Deadline?
  @State private var itemToDelete: CalendarItem?
  @State private var hapticTrigger = 0
  private let initialFilter: CalendarFilter

  init(filter: CalendarFilter = .all) {
    initialFilter = filter
  }

  private var showsDeleteConfirmation: Binding<Bool> {
    Binding(get: { itemToDelete != nil }, set: { if !$0 { itemToDelete = nil } })
  }

  var body: some View {
    SkeletonReveal(isLoading: viewModel.showsSkeleton) {
      SkeletonListView(label: String(localized: "Loading calendar"))
    } content: {
      content
    }
    .navigationTitle("Calendar")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(for: EventDestination.self) { destination in
      switch destination {
      case .detail(let eventId):
        EventDetailView(eventId: eventId)
          .navigationTransition(.zoom(sourceID: eventId, in: rowZoomNamespace))
      }
    }
    .writeGated(by: viewModel.events.writeGate)
    .searchable(text: $viewModel.searchText, prompt: "Search")
    .toolbar { toolbar }
    .onAppear { if !viewModel.hasTriedLoading { viewModel.filter = initialFilter } }
    .task { await viewModel.load() }
    .refreshable { await viewModel.load() }
    .onChange(of: viewModel.deadlines.owner) { _, new in
      // The athlete was switched, or the family landed after this screen opened: load again, and finish a tap on
      // Add event that came too early.
      guard new.familyUnitId != nil, new.userId != nil else { return }
      Task { await viewModel.load() }
      guard pendingCreateEventTap else { return }
      pendingCreateEventTap = false
      addEvent()
    }
    .alert("Error", isPresented: $viewModel.isShowingActionError, presenting: viewModel.actionError) { _ in
      Button("Got it", role: .cancel) {}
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
            Task { await viewModel.events.loadEvents() }
          }
        )
      }
    }
    .sheet(isPresented: $isAddingDeadline) {
      AddDeadlineSheet(
        schools: viewModel.deadlines.schools,
        saveError: viewModel.deadlines.saveError,
        onSave: { label, date, category, schoolId in
          let saved = await viewModel.deadlines.addDeadline(label: label, date: date, category: category, schoolId: schoolId)
          if saved { isAddingDeadline = false }
          return saved
        },
        onCancel: { isAddingDeadline = false }
      )
    }
    .sheet(item: $deadlineToEdit) { deadline in
      AddDeadlineSheet(
        existingDeadline: deadline,
        schools: viewModel.deadlines.schools,
        saveError: viewModel.deadlines.saveError,
        onSave: { label, date, category, schoolId in
          let saved = await viewModel.deadlines.updateDeadline(
            id: deadline.id, label: label, date: date, category: category, schoolId: schoolId)
          if saved { deadlineToEdit = nil }
          return saved
        },
        onCancel: { deadlineToEdit = nil }
      )
    }
    .confirmationDialog("Delete?", isPresented: showsDeleteConfirmation, titleVisibility: .visible, presenting: itemToDelete) { item in
      Button("Delete", role: .destructive) {
        hapticTrigger += 1
        Task { await viewModel.delete(item) }
      }
      Button("Cancel", role: .cancel) {}
    } message: { item in
      Text("Delete \"\(item.title)\"? This can't be undone.")
    }
    .sensoryFeedback(.warning, trigger: hapticTrigger)
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Button {
        viewModel.showsMonth.toggle()
      } label: {
        Image(systemName: viewModel.showsMonth ? "list.bullet" : "calendar")
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .accessibilityLabel(viewModel.showsMonth ? String(localized: "Show list") : String(localized: "Show month"))
    }
    ToolbarItem(placement: .topBarTrailing) {
      Menu {
        Button("Add event", systemImage: "calendar.badge.plus") { addEvent() }
        Button("Add deadline", systemImage: "flag") {
          if viewModel.canChange() { isAddingDeadline = true }
        }
      } label: {
        Image(systemName: "plus")
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(Rectangle())
      }
      .accessibilityLabel(String(localized: "Add to calendar"))
    }
  }

  private func addEvent() {
    guard viewModel.canChange() else { return }
    guard let userId = viewModel.events.targetUserId, let familyUnitId = viewModel.events.familyUnitId else {
      pendingCreateEventTap = true
      return
    }
    createEventContext = CreateEventContext(userId: userId, familyUnitId: familyUnitId)
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    List {
      Section {
        Picker("Show", selection: $viewModel.filter) {
          ForEach(CalendarFilter.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
      }

      if viewModel.events.loadFailed {
        failureRow(String(localized: "Couldn't load your events")) { await viewModel.events.loadEvents() }
      }
      if viewModel.deadlines.loadFailed {
        failureRow(String(localized: "Couldn't load your deadlines")) { await viewModel.deadlines.loadDeadlines() }
      }

      if viewModel.stepsFailed {
        failureRow(String(localized: "Couldn't load your event steps")) { await viewModel.loadSteps() }
      }

      if viewModel.showsMonth {
        month
      } else {
        list
      }
    }
    .listStyle(.insetGrouped)
  }

  @ViewBuilder
  private var list: some View {
    if viewModel.visibleItems.isEmpty && !viewModel.hasFailure {
      emptyState
    }
    ForEach(viewModel.upcoming) { group in
      Section(CalendarViewModel.monthTitle(group.month)) { rows(group.items) }
    }
    if !viewModel.past.isEmpty {
      Section {
        Button(viewModel.showsPast ? String(localized: "Hide past") : String(localized: "Show past (\(viewModel.past.count))")) {
          withAnimation { viewModel.showsPast.toggle() }
        }
      }
      if viewModel.showsPast {
        ForEach(viewModel.past.groupedByMonth) { group in
          Section(CalendarViewModel.monthTitle(group.month)) { rows(group.items) }
        }
      }
    }
  }

  @ViewBuilder
  private var month: some View {
    Section {
      CalendarMonthGrid(
        title: viewModel.displayedMonthTitle,
        days: viewModel.monthDays,
        items: viewModel.visibleItems,
        selectedDay: $viewModel.selectedDay,
        onChangeMonth: { viewModel.showMonth(offsetBy: $0) }
      )
    }
    if let day = viewModel.selectedDay, !viewModel.selectedDayItems.isEmpty {
      Section(CalendarViewModel.dayTitle(day)) { rows(viewModel.selectedDayItems) }
    }
  }

  @ViewBuilder
  private func rows(_ items: [CalendarItem]) -> some View {
    ForEach(items) { item in
      switch item {
      case .event(let event): eventRow(event)
      case .deadline(let deadline): deadlineRow(deadline)
      case .step(let item):
        NavigationLink(value: EventDestination.detail(item.event.id)) { CalendarStepRow(item: item) }
      }
    }
  }

  @ViewBuilder
  private func eventRow(_ event: FullEvent) -> some View {
    NavigationLink(value: EventDestination.detail(event.id)) {
      EventRowView(event: event)
    }
    .matchedTransitionSource(id: event.id, in: rowZoomNamespace)
    .accessibilityLabel(rowLabel(event))
    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
      deleteButton(.event(event))
    }
  }

  @ViewBuilder
  private func deadlineRow(_ deadline: UnifiedDeadline) -> some View {
    if let own = deadline.userDeadline {
      Button { if viewModel.canChange() { deadlineToEdit = own } } label: { DeadlineRow(deadline: deadline) }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "Opens the deadline to edit"))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
          deleteButton(.deadline(deadline))
        }
    } else {
      DeadlineRow(deadline: deadline)
    }
  }

  @ViewBuilder
  private func deleteButton(_ item: CalendarItem) -> some View {
    Button(role: .destructive) {
      if viewModel.canChange() { itemToDelete = item }
    } label: {
      Label("Delete", systemImage: "trash")
    }
  }

  @ViewBuilder
  private func failureRow(_ message: String, retry: @escaping () async -> Void) -> some View {
    Section {
      VStack(alignment: .leading, spacing: 8) {
        Label(message, systemImage: "exclamationmark.triangle")
          .font(.brand(.subheadline, weight: .medium))
        Button("Try again") { Task { await retry() } }
      }
    }
  }

  @ViewBuilder
  private var emptyState: some View {
    Section {
      if !viewModel.searchText.isEmpty {
        ContentUnavailableView.search(text: viewModel.searchText)
      } else if viewModel.filter == .deadlines {
        ContentUnavailableView(
          "No deadlines yet", systemImage: "flag",
          description: Text("Add one, such as an application or financial aid date."))
      } else {
        ContentUnavailableView {
          Label(viewModel.filter == .events ? "No events yet" : "Nothing here yet", systemImage: "calendar")
        } description: {
          Text("Coaches want to see you compete. Add a camp, showcase or visit.")
        } actions: {
          Button("Add event") { addEvent() }
            .buttonStyle(.borderedProminent)
        }
      }
    }
  }

  private func rowLabel(_ event: FullEvent) -> String {
    let type = EventType(rawValue: event.type)?.displayName ?? event.type
    return String(localized: "\(type): \(event.name), \(event.startDate), \(event.status().label)")
  }
}

#if DEBUG
extension CalendarView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: CalendarViewModel) {
    self.init()
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
