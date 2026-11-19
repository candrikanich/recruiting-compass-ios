import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "TimelineViewModel")

@Observable
@MainActor
final class TimelineViewModel {

  nonisolated deinit {}
  var tasksByGrade: [Int: [TaskWithStatus]] = [:]
  var currentPhase: TimelinePhase = .freshman
  var statusScore: StatusScore?
  var milestoneProgress: MilestoneProgress?
  var canAdvancePhase = false
  var graduationYear: Int?
  /// Sourced from the same player-preferences fetch as `graduationYear` — mirrors
  /// `DashboardViewModel.athleteSport`/`athleteGender`. Drives the Guidance tab's
  /// sport-aware calendar widget.
  var athleteSport: String?
  var athleteGender: String?
  var isLoading = false
  var errorMessage: String?
  var expandedPhaseGrade: Int?
  var showSuccessMessage = false

  /// Top-priority "what matters now" task for the current phase, from the shared
  /// web endpoint. Drives the dashboard summary card's current-task.
  var currentTask: WhatMattersItem?

  /// Top-5 "what matters now" items, server-ranked, for the guidance widget.
  var whatMattersItems: [WhatMattersItem] = []

  /// True only once a phase fetch for the athlete on screen has returned. `currentPhase` defaults to freshman, so
  /// without this a failed fetch (or a switch to another athlete) would show freshman steps as if they were right.
  private(set) var isPhaseResolved = false

  /// Family-wide coach / conversation counts and the favorite school. `nil` until loaded or when a read failed,
  /// which hides the status score (fail closed).
  private(set) var firstRunSignals: FirstRunSignals?

  var isStatusScoreVisible: Bool { firstRunSignals?.isStatusScoreVisible ?? false }
  var favoriteSchoolName: String? { firstRunSignals?.favoriteSchoolName }

  /// The next one to three steps for the athlete's grade; empty until the phase is known.
  var nextSteps: [WhatMattersItem] {
    isPhaseResolved ? Array(whatMattersItems.prefix(Self.maxNextSteps)) : []
  }

  /// The score and its server-derived color, or `nil` while it must stay hidden.
  var visibleStatus: DashboardTimelineSummaryCard.Status? {
    guard isStatusScoreVisible, let statusScore else { return nil }
    return .init(score: statusScore.score, color: statusScore.color)
  }

  /// Hidden while the first load is in flight; afterwards shown either with steps or with the failure message.
  var shouldShowNextStepsCard: Bool {
    guard !isLoading else { return false }
    return isPhaseResolved || errorMessage != nil
  }

  private static let maxNextSteps = 3
  @ObservationIgnored private var loadedAthleteId: String?
  @ObservationIgnored private var loadGeneration = 0

  var isViewingAsParent: Bool { familyManager.isParentViewingAthlete }
  /// Friendly explanation shown when a parent tries an action that stays with the athlete.
  var restrictionNotice: String?
  var currentAthleteId: String? {
    if let athlete = familyManager.selectedAthlete { return athlete.userId }
    return authManager.user?.id
  }

  @ObservationIgnored private var inFlightLoad: (key: String, task: Task<Void, Never>)?

  private let tasksService: any TasksManaging
  private let apiService: any TimelineAPIManaging
  private let preferenceService: any PreferenceManaging
  private let authManager: any AuthManaging
  private let familyManager: FamilyManager
  private let dashboardService: any DashboardManaging

  var allTasks: [TaskWithStatus] {
    tasksByGrade.values.flatMap { $0 }
  }

  var taskCompletedCount: Int {
    allTasks.count(where: { $0.effectiveStatus == .completed })
  }

  var taskTotalCount: Int {
    allTasks.count
  }

  var milestonesCompletedCount: Int {
    milestoneProgress?.completedCount ?? 0
  }

  var milestonesTotalCount: Int {
    milestoneProgress?.totalCount ?? 0
  }

  var statusLabel: StatusLabel? { statusScore?.label }
  var statusScoreValue: Int { statusScore?.score ?? 0 }

  init(
    tasksService: (any TasksManaging)? = nil,
    apiService: (any TimelineAPIManaging)? = nil,
    preferenceService: (any PreferenceManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    familyManager: FamilyManager? = nil,
    dashboardService: (any DashboardManaging)? = nil
  ) {
    self.tasksService = tasksService ?? TasksServiceImpl(supabaseManager: .shared)
    self.apiService = apiService ?? TimelineAPIService()
    self.preferenceService = preferenceService ?? PreferenceServiceImpl(supabaseManager: .shared)
    self.authManager = authManager ?? AuthManager.shared
    self.familyManager = familyManager ?? .shared
    self.dashboardService = dashboardService ?? DashboardServiceImpl(supabaseManager: .shared)
  }

  func load() async {
    guard let athleteId = currentAthleteId else {
      errorMessage = "Unable to load timeline."
      return
    }
    await coalescing("full:\(athleteId)") { await self.performLoad(athleteId: athleteId) }
  }

  /// Phase, status score and top priority only — what the dashboard card shows. Skips the task list
  /// and player preferences, which only the Timeline screen reads.
  func loadSummary() async {
    guard let athleteId = currentAthleteId else {
      errorMessage = "Unable to load timeline."
      return
    }
    await coalescing("summary:\(athleteId)") { await self.performSummaryLoad() }
  }

  /// Joins a load already in flight for the same key instead of starting a second one. The dashboard
  /// asks twice at launch: from `.task`, then again when the family finishes loading.
  private func coalescing(_ key: String, _ operation: @escaping @MainActor () async -> Void) async {
    if let inFlightLoad, inFlightLoad.key == key {
      await inFlightLoad.task.value
      return
    }
    let task = Task { await operation() }
    inFlightLoad = (key, task)
    await task.value
    if inFlightLoad?.key == key { inFlightLoad = nil }
  }

  private func performLoad(athleteId: String) async {
    let token = beginLoad()
    isLoading = true
    errorMessage = nil
    defer { endLoad(token) }

    do {
      async let prefsResult = preferenceService.fetchPreferences(category: .player, userId: athleteId) as PlayerDetails?
      async let tasksResult = tasksService.fetchAllTasksWithStatus(athleteId: athleteId)
      async let summaryResult: Void = fetchSummary(token)

      let prefs = try await prefsResult
      graduationYear = prefs?.graduationYear
      athleteSport = prefs?.primarySport
      athleteGender = prefs?.gender
      tasksByGrade = try await tasksResult.mapValues { TimelineTaskSort.sorted($0) }
      try await summaryResult

      if expandedPhaseGrade == nil {
        expandedPhaseGrade = currentPhase.gradeLevel
      }
    } catch {
      logger.error("Failed to load timeline: \(error.localizedDescription)")
      guard isCurrent(token) else { return }
      errorMessage = "Failed to load timeline. Please try again."
    }
  }

  private func performSummaryLoad() async {
    let token = beginLoad()
    isLoading = true
    errorMessage = nil
    defer { endLoad(token) }

    do {
      try await fetchSummary(token)
    } catch {
      logger.error("Failed to load timeline summary: \(error.localizedDescription)")
      guard isCurrent(token) else { return }
      errorMessage = "Failed to load timeline. Please try again."
    }
  }

  /// Drops everything that described another athlete, so a switch (or a failed load) never shows their steps,
  /// phase or score as this athlete's.
  private func resetSummaryIfAthleteChanged() {
    guard loadedAthleteId != currentAthleteId else { return }
    loadedAthleteId = currentAthleteId
    isPhaseResolved = false
    statusScore = nil
    currentTask = nil
    whatMattersItems = []
    firstRunSignals = nil
  }

  /// Identifies one load. `coalescing` runs loads in an unstructured Task, so `.task(id:)` cancellation on an
  /// athlete switch doesn't stop one landing late. A load only writes while its token is current: no newer load has
  /// started (also closes A, then B, then A again, where the old A load would overwrite the new one) and the athlete
  /// it started for is still the one on screen (a switch with no reload yet).
  private struct LoadToken {
    let generation: Int
    let athleteId: String?
  }

  private func beginLoad() -> LoadToken {
    loadGeneration += 1
    resetSummaryIfAthleteChanged()
    return LoadToken(generation: loadGeneration, athleteId: currentAthleteId)
  }

  private func isCurrent(_ token: LoadToken) -> Bool {
    token.generation == loadGeneration && token.athleteId == currentAthleteId
  }

  /// A superseded load leaves `isLoading` to the newer one, which clears it when it finishes.
  private func endLoad(_ token: LoadToken) {
    guard token.generation == loadGeneration else { return }
    isLoading = false
  }

  private func fetchFirstRunSignals(_ token: LoadToken) async {
    guard let familyUnitId = familyManager.familyUnitId else {
      firstRunSignals = nil
      return
    }
    do {
      let signals = try await dashboardService.fetchFirstRunSignals(familyUnitId: familyUnitId)
      guard isCurrent(token) else { return }
      firstRunSignals = signals
    } catch {
      logger.error("first-run signals failed (non-fatal): \(error.localizedDescription)")
      guard isCurrent(token) else { return }
      firstRunSignals = nil
    }
  }

  private func fetchSummary(_ token: LoadToken) async throws {
    do {
      try await fetchSummaryUnchecked(token)
    } catch {
      if isCurrent(token) { isPhaseResolved = false }
      throw error
    }
  }

  private func fetchSummaryUnchecked(_ token: LoadToken) async throws {
    let accessToken = authManager.session?.accessToken

    let athleteId = familyManager.selectedAthlete?.userId
    async let signalsResult: Void = fetchFirstRunSignals(token)
    async let phaseResult = apiService.fetchPhase(accessToken: accessToken, athleteId: athleteId)
    async let statusResult = apiService.fetchStatus(accessToken: accessToken, athleteId: athleteId)
    async let whatMattersResult = apiService.fetchWhatMattersNow(accessToken: accessToken, athleteId: athleteId)

    let phaseData = try await phaseResult
    guard isCurrent(token) else { return }
    currentPhase = phaseData.phase
    milestoneProgress = phaseData.milestoneProgress
    canAdvancePhase = phaseData.canAdvance

    let status = try await statusResult
    guard isCurrent(token) else { return }
    statusScore = StatusScore(score: status.score, label: status.label, breakdown: status.breakdown)

    // Non-fatal: a missing/failing what-matters-now endpoint must degrade to
    // "no pending priorities", not abort the whole timeline load. The card
    // already renders on statusScore alone.
    let items: [WhatMattersItem]
    do {
      items = try await whatMattersResult
    } catch {
      logger.error("what-matters-now failed (non-fatal): \(error.localizedDescription)")
      items = []
    }
    guard isCurrent(token) else { return }
    whatMattersItems = Array(items.prefix(5))
    currentTask = items.first

    await signalsResult
    guard isCurrent(token) else { return }
    isPhaseResolved = true

    logger.info("Timeline loaded: phase=\(phaseData.phase.rawValue), status=\(status.score)/100")
  }

  /// Always fetches: a refresh follows a write or a pull-to-refresh, so joining a load that started
  /// earlier would show stale data.
  func refresh() async {
    guard let athleteId = currentAthleteId else {
      errorMessage = "Unable to load timeline."
      return
    }
    await performLoad(athleteId: athleteId)
  }

  func setExpandedPhase(grade: Int?) {
    expandedPhaseGrade = grade
  }

  func togglePhaseExpanded(grade: Int) {
    if expandedPhaseGrade == grade {
      expandedPhaseGrade = nil
    } else {
      expandedPhaseGrade = grade
    }
  }

  func markComplete(taskId: String) async {
    guard !isViewingAsParent else {
      restrictionNotice = familyManager.completeTaskRestrictionNotice
      return
    }
    guard let athleteId = currentAthleteId else { return }

    guard let task = allTasks.first(where: { $0.id == taskId }), !task.isLocked else { return }

    do {
      _ = try await tasksService.updateTaskStatus(taskId: taskId, status: .completed, userId: athleteId)
      showSuccessMessage = true

      // Invalidate TasksListViewModel's cached list (Phase 3.6) for this
      // task's grade level so it shows correctly on next visit to the
      // grade-level task list screen instead of waiting out the TTL.
      if let athleteId = currentAthleteId {
        await InMemoryCache.shared.remove(forKey: ListCacheKeys.tasks(athleteId: athleteId, gradeLevel: task.gradeLevel))
      }

      await refresh()
    } catch {
      logger.error("Failed to mark task complete: \(error.localizedDescription)")
      errorMessage = "Failed to update task. Please try again."
    }
  }

  func clearSuccessMessage() {
    showSuccessMessage = false
  }

}
