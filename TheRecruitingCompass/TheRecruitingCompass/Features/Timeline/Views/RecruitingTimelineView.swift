import SwiftUI

enum TimelineTab: String, CaseIterable, Identifiable {
  case tasks
  case guidance

  var id: String { rawValue }

  var displayLabel: String {
    switch self {
    case .tasks: return String(localized: "Tasks")
    case .guidance: return String(localized: "Guidance")
    }
  }
}

struct RecruitingTimelineView: View {
  @State private var viewModel: TimelineViewModel
  @Environment(FamilyManager.self) private var familyManager
  @Environment(FeatureFlagStore.self) private var featureFlags: FeatureFlagStore?
  @Environment(NuxProgressManager.self) private var nuxProgressManager
  @State private var lockedTaskAlertTask: TaskWithStatus?
  @State private var selectedTab: TimelineTab = .tasks
  @State private var highlightedTaskId: String?
  @State private var showingTask: Task<Void, Never>?
  @State private var sheet: Sheet?
  @Environment(\.switchTab) private var switchTab
  @Environment(\.linkedTimelineTask) private var linkedTask
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(viewModel: TimelineViewModel? = nil) {
    _viewModel = State(initialValue: viewModel ?? TimelineViewModel())
  }

  private enum Sheet: String, Identifiable {
    case logInteraction, playerDetails
    var id: String { rawValue }
  }

  private var headerTitle: String {
    if viewModel.isViewingAsParent, let athlete = familyManager.selectedAthlete {
      return String(localized: "\(athlete.user?.fullName ?? "Athlete")'s Timeline")
    }
    return String(localized: "Recruiting timeline")
  }

  private var showLockedTaskAlert: Binding<Bool> {
    Binding(
      get: { lockedTaskAlertTask != nil },
      set: { if !$0 { lockedTaskAlertTask = nil } }
    )
  }

  private let phaseOrder: [(Int, TimelinePhase)] = [
    (9, .freshman),
    (10, .sophomore),
    (11, .junior),
    (12, .senior)
  ]

  /// Opens the task's year and details, scrolls to it and marks it for a moment, as web does.
  private func showTask(_ taskId: String, proxy: ScrollViewProxy) {
    selectedTab = .tasks
    guard let grade = viewModel.grade(ofTask: taskId) else { return }
    viewModel.setExpandedPhase(grade: grade)
    highlightedTaskId = taskId
    showingTask?.cancel()
    showingTask = Task {
      do {
        try await Task.sleep(for: .milliseconds(350))
        // The year first: its rows don't exist for the scroll view until the card has been on screen.
        proxy.scrollTo("phase-\(grade)", anchor: .top)
        try await Task.sleep(for: .milliseconds(50))
        Motion.withMotion(Motion.reveal, reduceMotion: reduceMotion) { proxy.scrollTo("task-\(taskId)", anchor: .top) }
        try await Task.sleep(for: .seconds(2))
        Motion.withMotion(Motion.reveal, reduceMotion: reduceMotion) { highlightedTaskId = nil }
      } catch {
        // Cancelled: another task was opened.
      }
    }
  }

  /// Waits for a load that worked: a link can arrive before the tasks do, or while an error is covering them.
  private func showLinkedTask(proxy: ScrollViewProxy) {
    guard let taskId = linkedTask.wrappedValue, !viewModel.isLoading, viewModel.errorMessage == nil,
          !viewModel.allTasks.isEmpty
    else { return }
    // Cleared even when the task is gone: Timeline is still the right place, and a later reload must not jump.
    linkedTask.wrappedValue = nil
    showTask(taskId, proxy: proxy)
  }

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: 16) {
          if viewModel.isViewingAsParent {
            ViewingAthleteBar(
              athleteFullName: familyManager.selectedAthlete?.user?.fullName,
              showsTaskNote: true,
              choices: familyManager.familyChoices,
              selectedFamilyId: familyManager.familyUnitId,
              onSwitch: { familyId in Task { await familyManager.switchFamily(to: familyId) } }
            )
          }
          Text(headerTitle)
            .font(.brand(.title2, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
          Picker("View", selection: $selectedTab) {
            ForEach(TimelineTab.allCases) { tab in
              Text(tab.displayLabel).tag(tab)
            }
          }
          .pickerStyle(.segmented)
          .padding(.horizontal)

          switch selectedTab {
          case .tasks:
            TimelineMainContent(
              isLoading: viewModel.isLoading,
              tasksByGrade: viewModel.tasksByGrade,
              errorMessage: viewModel.errorMessage,
              pace: viewModel.visiblePace,
              needsGraduationYear: viewModel.needsGraduationYear,
              taskCompletedCount: viewModel.taskCompletedCount,
              taskTotalCount: viewModel.taskTotalCount,
              milestonesCompletedCount: viewModel.milestonesCompletedCount,
              milestonesTotalCount: viewModel.milestonesTotalCount,
              showSuccessMessage: viewModel.showSuccessMessage,
              currentPhase: viewModel.shownPhase,
              expandedPhaseGrade: viewModel.expandedPhaseGrade,
              isViewingAsParent: viewModel.isViewingAsParent,
              highlightedTaskId: highlightedTaskId,
              phaseOrder: phaseOrder,
              onTogglePhase: { grade in viewModel.togglePhaseExpanded(grade: grade) },
              onTaskCheckboxTap: { taskId in Task { await viewModel.markComplete(taskId: taskId) } },
              onLockedTaskTap: { lockedTaskAlertTask = $0 },
              onRetry: { Task { await viewModel.refresh() } },
              onPaceAction: { action in
                switch action {
                case .logConversation: sheet = .logInteraction
                case .contactCoach: switchTab(.coaches)
                case .finishTask:
                  guard let grade = viewModel.currentPhase.gradeLevel else { return }
                  viewModel.setExpandedPhase(grade: grade)
                  withAnimation { proxy.scrollTo("phase-\(grade)", anchor: .top) }
                }
              },
              onAddGraduationYear: { sheet = .playerDetails }
            )
          case .guidance:
            TimelineGuidanceView(
              viewModel: viewModel,
              sport: viewModel.athleteSport,
              gender: viewModel.athleteGender,
              familyUnitId: familyManager.familyUnitId,
              graduationYear: viewModel.graduationYear,
              onSelectTask: { showTask($0, proxy: proxy) }
            )
          }
        }
        .padding(.vertical, 16)
      }
      .refreshable { await viewModel.refresh() }
      .sensoryFeedback(.success, trigger: viewModel.completionCount)
      .onChange(of: viewModel.completionCount) {
        AccessibilityNotification.Announcement(String(localized: "Task completed")).post()
      }
      .task {
        viewModel.isOverviewEnabled = { [featureFlags] in featureFlags.isEnabled(.athleteOverview) }
        await viewModel.load()
        showLinkedTask(proxy: proxy)
        nuxProgressManager.completeItem(.checkTimeline)
      }
      .onChange(of: familyManager.selectedAthleteId) { _, _ in
        Task { await viewModel.load() }
      }
      .onChange(of: linkedTask.wrappedValue) { showLinkedTask(proxy: proxy) }
      .onChange(of: viewModel.isLoading) { showLinkedTask(proxy: proxy) }
      .alert("Complete prerequisites first", isPresented: showLockedTaskAlert) {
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
      .sheet(item: $sheet, onDismiss: { Task { await viewModel.refresh() } }, content: { sheet in
        switch sheet {
        case .logInteraction:
          ActionItemAddInteractionSheet(
            familyUnitId: FamilyUnitID.normalized(familyManager.currentMember?.familyUnitId),
            userId: AuthManager.shared.user?.id ?? "")
        case .playerDetails: PlayerDetailsSheet()
        }
      })
      .navigationTitle("Timeline")
      .accessibilityIdentifier("recruiting_timeline_view")
    }
  }
}

// MARK: - Private Subviews

private struct TimelineMainContent: View {
  let isLoading: Bool
  let tasksByGrade: [Int: [TaskWithStatus]]
  let errorMessage: String?
  let pace: PaceRow.Pace?
  let needsGraduationYear: Bool
  let taskCompletedCount: Int
  let taskTotalCount: Int
  let milestonesCompletedCount: Int
  let milestonesTotalCount: Int
  let showSuccessMessage: Bool
  let currentPhase: TimelinePhase?
  let expandedPhaseGrade: Int?
  let isViewingAsParent: Bool
  let highlightedTaskId: String?
  let phaseOrder: [(Int, TimelinePhase)]
  let onTogglePhase: (Int) -> Void
  let onTaskCheckboxTap: (String) -> Void
  let onLockedTaskTap: (TaskWithStatus) -> Void
  let onRetry: () -> Void
  let onPaceAction: (PaceAction) -> Void
  let onAddGraduationYear: () -> Void

  private var allTasksEmpty: Bool {
    phaseOrder.allSatisfy { grade, _ in (tasksByGrade[grade] ?? []).isEmpty }
  }

  var body: some View {
    if isLoading, tasksByGrade.isEmpty {
      LoadingStateView(message: "Loading timeline...")
        .padding(.horizontal)
    } else if let error = errorMessage {
      InlineErrorView(message: error, onRetry: onRetry)
        .padding(.horizontal)
    } else if allTasksEmpty {
      ContentUnavailableView(
        "No timeline tasks",
        systemImage: "calendar",
        description: Text("The steps in your plan will appear here, year by year.")
      )
    } else {
      if needsGraduationYear {
        AddGraduationYearButton(action: onAddGraduationYear)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal)
      }
      if let pace {
        PaceRow(pace: pace) { onPaceAction(pace.action) }
          .padding(.horizontal)
      }

      TimelineStatPills(
        taskCompleted: taskCompletedCount,
        taskTotal: taskTotalCount,
        milestonesCompleted: milestonesCompletedCount,
        milestonesTotal: milestonesTotalCount
      )
      .padding(.horizontal)

      if showSuccessMessage {
        SuccessRevealMessage(text: String(localized: "Great job!"), spokenText: String(localized: "Great job"))
      }

      ForEach(phaseOrder, id: \.0) { grade, phase in
        PhaseCard(
          phase: phase,
          tasks: tasksByGrade[grade] ?? [],
          isCurrentPhase: currentPhase == phase,
          isExpanded: expandedPhaseGrade == grade,
          isViewingAsParent: isViewingAsParent,
          highlightedTaskId: highlightedTaskId,
          onToggle: { onTogglePhase(grade) },
          onTaskCheckboxTap: { taskId in onTaskCheckboxTap(taskId) },
          onLockedTaskTap: { task in onLockedTaskTap(task) }
        )
        .padding(.horizontal)
        .id("phase-\(grade)")
      }
    }
  }
}

#Preview {
  NavigationStack {
    RecruitingTimelineView()
      .environment(FamilyManager.shared)
  }
}
