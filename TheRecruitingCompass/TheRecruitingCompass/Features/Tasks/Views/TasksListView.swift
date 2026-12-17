import SwiftUI

struct TasksListView: View {
  @State private var viewModel = TasksListViewModel()
  @Environment(FamilyManager.self) private var familyManager
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var lockedTaskAlertTask: TaskWithStatus?
  @State private var successMessageDismissWork: Task<Void, Never>?
  @State private var realtimeService: (any TasksRealtimeManaging)?
  private var makeRealtimeService: @Sendable () -> any TasksRealtimeManaging = { TasksRealtimeService() }

  private var statusFilterBinding: Binding<TaskStatusFilter> {
    Binding(
      get: { viewModel.statusFilter },
      set: { viewModel.setStatusFilter($0) }
    )
  }

  private var urgencyFilterBinding: Binding<TaskUrgencyFilter> {
    Binding(
      get: { viewModel.urgencyFilter },
      set: { viewModel.setUrgencyFilter($0) }
    )
  }

  private var headerTitle: String {
    if viewModel.isViewingAsParent, let athlete = familyManager.selectedAthlete {
      return String(localized: "\(athlete.user?.fullName ?? "Athlete")'s Tasks")
    }
    return String(localized: "My tasks")
  }

  var body: some View {
    ScrollView {
      LazyVStack(spacing: 16) {
        parentBannerIfNeeded
        Text(headerTitle)
          .font(.brand(.title2, weight: .semibold))
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal)
        athleteSwitcherIfNeeded
        mainContent
      }
      .padding(.vertical, 16)
    }
    .refreshable { await viewModel.refresh() }
    .task {
      await viewModel.loadTasks()
      await subscribeRealtime()
    }
    .onDisappear {
      let service = realtimeService
      realtimeService = nil
      Task { await service?.unsubscribe() }
    }
    .onChange(of: viewModel.showSuccessMessage) { _, show in
      if show {
        successMessageDismissWork?.cancel()
        successMessageDismissWork = Task {
          try? await Task.sleep(for: .seconds(3))
          guard !Task.isCancelled else { return }
          viewModel.clearSuccessMessage()
        }
      }
    }
    .sensoryFeedback(.success, trigger: viewModel.completionCount)
    .onChange(of: viewModel.completionCount) {
      AccessibilityNotification.Announcement(String(localized: "Task completed")).post()
    }
    .alert("Complete prerequisites first", isPresented: Binding(
      get: { lockedTaskAlertTask != nil },
      set: { if !$0 { lockedTaskAlertTask = nil } }
    )) {
    } message: {
      if let task = lockedTaskAlertTask {
        Text("Complete these tasks first: \(task.prerequisiteTasks.map(\.title).joined(separator: ", "))")
      }
    }
    .alert("Only the athlete can do this", isPresented: Binding(
      get: { viewModel.restrictionNotice != nil },
      set: { if !$0 { viewModel.restrictionNotice = nil } }
    )) {
    } message: {
      Text(viewModel.restrictionNotice ?? "")
    }
    .navigationTitle("Tasks")
    .accessibilityIdentifier("tasks_list_view")
  }

  @ViewBuilder
  private var parentBannerIfNeeded: some View {
    if viewModel.isViewingAsParent {
      TasksParentBanner(
        athleteName: familyManager.selectedAthlete?.user?.fullName ?? "Athlete",
        onDismiss: { familyManager.clearAthleteSelection() }
      )
    }
  }

  @ViewBuilder
  private var athleteSwitcherIfNeeded: some View {
    if viewModel.isViewingAsParent, !familyManager.athletes.isEmpty {
      AthleteSelector(
        athletes: familyManager.athletes,
        familyLabels: familyManager.familyLabels,
        selectedAthleteId: familyManager.selectedAthleteId,
        onSelect: { athleteId in
          familyManager.selectAthlete(athleteId)
          Task { await viewModel.loadTasks() }
        }
      )
      .padding(.horizontal)
    }
  }

  @ViewBuilder
  private var mainContent: some View {
    if viewModel.isLoading, viewModel.tasks.isEmpty {
      SkeletonListView(label: String(localized: "Loading tasks"))
    } else if let error = viewModel.errorMessage {
      InlineErrorView(message: error, onRetry: { Task { await viewModel.refresh() } })
        .padding(.horizontal)
    } else {
      TasksProgressCard(
        completed: viewModel.progressCompleted,
        total: viewModel.progressTotal,
        percentage: viewModel.progressPercentage
      )
      .padding(.horizontal)

      TasksFilterBar(statusFilter: statusFilterBinding, urgencyFilter: urgencyFilterBinding)
      .padding(.top, 4)

      if viewModel.showSuccessMessage {
        SuccessRevealMessage(text: String(localized: "Great job!"), spokenText: String(localized: "Great job"))
      }

      if viewModel.filteredTasks.isEmpty {
        emptyState
      } else {
        ForEach(viewModel.filteredTasks) { task in
          taskCardRow(task)
        }
      }
    }
  }

  private func taskCardRow(_ task: TaskWithStatus) -> some View {
    TaskCard(
      task: task,
      isExpanded: viewModel.expandedTaskId == task.id,
      isViewingAsParent: viewModel.isViewingAsParent,
      onToggleExpand: {
        Motion.withMotion(Motion.expand, reduceMotion: reduceMotion) { viewModel.toggleExpanded(taskId: task.id) }
      },
      onCheckboxTap: { Task { await viewModel.markComplete(taskId: task.id) } },
      onLockedCheckboxTap: task.isLocked ? { lockedTaskAlertTask = task } : nil
    )
    .opacity(viewModel.isDimmed(taskId: task.id) ? 0.55 : 1)
    .animation(Motion.animation(Motion.expand, reduceMotion: reduceMotion), value: viewModel.expandedTaskId)
    .padding(.horizontal)
  }

  @ViewBuilder
  private var emptyState: some View {
    ContentUnavailableView(
      "No tasks",
      systemImage: "checkmark.circle",
      description: Text("No tasks available for this grade level")
    )
  }

  private func subscribeRealtime() async {
    guard realtimeService == nil, let athleteId = viewModel.currentAthleteId else { return }
    let service = makeRealtimeService()
    realtimeService = service
    do {
      try await service.subscribe(athleteId: athleteId) { [viewModel] in
        Task { await viewModel.refresh() }
      }
    } catch {
      // Non-fatal — page still works with pull-to-refresh
    }
  }
}

#Preview {
  NavigationStack {
    TasksListView()
      .environment(FamilyManager.shared)
  }
}

#if DEBUG
extension TasksListView {
  /// Test seam: the real screen around an injected view model and realtime channel (no backend).
  init(viewModel: TasksListViewModel, realtime: any TasksRealtimeManaging) {
    self.init()
    _viewModel = State(initialValue: viewModel)
    makeRealtimeService = { realtime }
  }
}
#endif
