import SwiftUI

/// Unified Deadlines page: user-created deadlines merged with NCAA
/// recruiting-calendar milestones, grouped by month, split into
/// Upcoming / Past. System items are read-only; user items support
/// swipe-to-delete.
struct DeadlinesListView: View {
  @State private var viewModel = DeadlinesListViewModel()
  @State private var deadlineToDelete: Deadline?
  @State private var deadlineToEdit: Deadline?
  @State private var isPastExpanded = false

  private var showDeleteConfirmation: Binding<Bool> {
    Binding(
      get: { deadlineToDelete != nil },
      set: { if !$0 { deadlineToDelete = nil } }
    )
  }

  var body: some View {
    // NOTE: no wrapping NavigationStack here — this view is pushed as a
    // destination inside MoreMenuView's own NavigationStack(path:). Nesting
    // a second NavigationStack is unsupported by SwiftUI and corrupts the
    // outer stack's path, breaking every subsequent More-menu push.
    Group {
      if viewModel.isLoading && viewModel.deadlines.isEmpty && viewModel.milestones.isEmpty {
        loadingState
      } else if viewModel.unifiedDeadlines.isEmpty {
        emptyState
      } else if viewModel.viewMode == .calendar {
        calendarContent
      } else {
        content
      }
    }
    .navigationTitle("Deadlines")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          viewModel.showAddSheet = true
        } label: {
          Image(systemName: "plus")
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Add deadline"))
        .accessibilityHint("Opens form to create a new deadline")
      }
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          viewModel.viewMode = viewModel.viewMode == .list ? .calendar : .list
        } label: {
          Image(systemName: viewModel.viewMode == .list ? "calendar" : "list.bullet")
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(String(
          localized: viewModel.viewMode == .list ? "Switch to calendar view" : "Switch to list view"
        ))
      }
    }
    .searchable(text: $viewModel.searchText, prompt: Text("Search deadlines"))
    .task { await viewModel.loadDeadlines() }
    .task { await viewModel.loadSchools() }
    .onChange(of: viewModel.familyUnitId) { oldValue, newValue in
      // familyManager.loadFamilyData() runs unawaited from Dashboard's
      // .task; if the user reaches Deadlines before it resolves,
      // familyUnitId is still nil and loadDeadlines() bails silently.
      // Re-run once it lands.
      guard oldValue == nil, newValue != nil else { return }
      Task { await viewModel.loadDeadlines() }
    }
    .refreshable { await viewModel.loadDeadlines() }
    .alert("Error", isPresented: $viewModel.isShowingErrorAlert, presenting: viewModel.errorMessage) { _ in
      Button("Retry") { Task { await viewModel.loadDeadlines() } }
      Button("Got it", role: .cancel) { viewModel.errorMessage = nil }
    } message: { error in
      Text(error)
    }
    .sheet(isPresented: $viewModel.showAddSheet) {
      AddDeadlineSheet(
        schools: viewModel.schools,
        onSave: { label, date, category, schoolId in
          let saved = await viewModel.addDeadline(label: label, date: date, category: category, schoolId: schoolId)
          if saved { viewModel.showAddSheet = false }
          return saved
        },
        onCancel: { viewModel.showAddSheet = false }
      )
    }
    .sheet(item: $deadlineToEdit) { deadline in
      AddDeadlineSheet(
        existingDeadline: deadline,
        schools: viewModel.schools,
        onSave: { label, date, category, schoolId in
          let saved = await viewModel.updateDeadline(
            id: deadline.id, label: label, date: date, category: category, schoolId: schoolId
          )
          if saved { deadlineToEdit = nil }
          return saved
        },
        onCancel: { deadlineToEdit = nil }
      )
    }
    .confirmationDialog("Remove deadline?", isPresented: showDeleteConfirmation, titleVisibility: .visible) {
      if let deadlineToDelete {
        Button("Remove", role: .destructive) {
          Task { await viewModel.removeDeadline(deadlineToDelete) }
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      if let deadlineToDelete {
        Text("Remove \"\(deadlineToDelete.label)\"? This cannot be undone.")
      }
    }
  }

  // MARK: - Content

  @ViewBuilder
  private var content: some View {
    VStack(spacing: 0) {
      categoryChips
      List {
        if !viewModel.groupedUpcoming.isEmpty {
          Section("Upcoming") {
            ForEach(viewModel.groupedUpcoming, id: \.month) { group in
              monthGroup(group)
            }
          }
        }

        if !viewModel.groupedPast.isEmpty {
          Section {
            if isPastExpanded {
              ForEach(viewModel.groupedPast, id: \.month) { group in
                monthGroup(group)
              }
            }
          } header: {
            Button {
              withAnimation { isPastExpanded.toggle() }
            } label: {
              HStack {
                Text("Past")
                Spacer()
                Image(systemName: isPastExpanded ? "chevron.up" : "chevron.down")
                  .symbolSwap(on: isPastExpanded, bounce: false)
              }
            }
            .accessibilityLabel(String(localized: "Past deadlines"))
            .accessibilityHint(isPastExpanded ? "Collapses past deadlines" : "Expands past deadlines")
          }
        }

        if viewModel.filteredDeadlines.isEmpty {
          Text("No matching deadlines")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)
        }
      }
      .listStyle(.insetGrouped)
    }
  }

  @ViewBuilder
  private var categoryChips: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        categoryChip(title: String(localized: "All"), isSelected: viewModel.selectedCategory == nil) {
          viewModel.selectedCategory = nil
        }
        ForEach(DeadlineCategory.selectableCases) { category in
          categoryChip(title: category.displayName, isSelected: viewModel.selectedCategory == category) {
            viewModel.selectedCategory = viewModel.selectedCategory == category ? nil : category
          }
        }
      }
      .padding(.horizontal)
      .padding(.vertical, 8)
    }
  }

  @ViewBuilder
  private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.brand(.subheadline))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(isSelected ? Color.accentColor : Color(.secondarySystemBackground))
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .clipShape(Capsule())
    }
    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
  }

  @ViewBuilder
  private func monthGroup(_ group: (month: String, items: [UnifiedDeadline])) -> some View {
    ForEach(group.items) { item in
      row(item)
    }
  }

  @ViewBuilder
  private func row(_ item: UnifiedDeadline) -> some View {
    DeadlineRow(deadline: item)
      .contentShape(Rectangle())
      .onTapGesture {
        guard let userDeadline = item.userDeadline else { return }
        deadlineToEdit = userDeadline
      }
      .swipeActions(edge: .trailing, allowsFullSwipe: false) {
        if let userDeadline = item.userDeadline {
          Button(role: .destructive) {
            deadlineToDelete = userDeadline
          } label: {
            Label("Remove", systemImage: "trash")
          }
        }
      }
  }

  // MARK: - Calendar view

  @ViewBuilder
  private var calendarContent: some View {
    ScrollView {
      VStack(spacing: 16) {
        HStack {
          Button {
            viewModel.goToPreviousMonth()
          } label: {
            Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
          }
          .accessibilityLabel(String(localized: "Previous month"))

          Spacer()
          Text(viewModel.displayedMonthTitle).font(.brand(.headline))
          Spacer()

          Button {
            viewModel.goToNextMonth()
          } label: {
            Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
          }
          .accessibilityLabel(String(localized: "Next month"))
        }
        .padding(.horizontal)

        DeadlinesCalendarGridView(
          days: viewModel.calendarDays,
          itemsByDate: viewModel.deadlinesByDate,
          selectedDate: $viewModel.selectedDate
        )

        if viewModel.selectedDate != nil {
          VStack(alignment: .leading, spacing: 8) {
            if viewModel.itemsForSelectedDate.isEmpty {
              Text("No deadlines on this day")
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            } else {
              ForEach(viewModel.itemsForSelectedDate) { item in
                DeadlineRow(deadline: item)
                  .padding(.horizontal)
              }
            }
          }
        }
      }
      .padding(.vertical)
    }
  }

  // MARK: - States

  @ViewBuilder
  private var loadingState: some View {
    SkeletonListView(label: String(localized: "Loading deadlines"))
  }

  @ViewBuilder
  private var emptyState: some View {
    EmptyStateView(
      icon: "calendar.badge.exclamationmark",
      title: String(localized: "No deadlines yet"),
      message: String(localized: "Track application, visit, and recruiting deadlines."),
      actionTitle: String(localized: "Add your first deadline"),
      actionHint: String(localized: "Opens the form to create a deadline")
    ) {
      viewModel.showAddSheet = true
    }
    .frame(maxHeight: .infinity)
  }
}

#if DEBUG
extension DeadlinesListView {
  /// Test seam: the real screen around an injected view model (services mocked, no backend).
  init(viewModel: DeadlinesListViewModel) {
    self.init()
    _viewModel = State(initialValue: viewModel)
  }
}
#endif
