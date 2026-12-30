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
  /// Bumps on every optimistic completion; views key haptics and announcements off it.
  private(set) var completionCount = 0
  /// A tap while that task's save is in flight is ignored: overlapping saves
  /// would roll back to a stale optimistic snapshot if both failed.
  @ObservationIgnored private var savingTaskIds: Set<String> = []

  /// Top-priority "what matters now" task for the current phase, from the shared
  /// web endpoint. Drives the dashboard summary card's current-task.
  var currentTask: WhatMattersItem?

  /// Top-5 "what matters now" items, server-ranked, for the guidance widget.
  var whatMattersItems: [WhatMattersItem] = []

  /// True only once a phase fetch for the athlete on screen has returned. `currentPhase` defaults to freshman, so
  /// without this a failed fetch (or a switch to another athlete) would show freshman steps as if they were right.
  private(set) var isPhaseResolved = false
  private var isGraduationYearOnFile = true

  /// Family-wide coach / conversation counts and the favorite school. `nil` until loaded or when a read failed,
  /// which hides the status score (fail closed).
  private(set) var firstRunSignals: FirstRunSignals?

  /// The what-matters-now request failed: the card must say so rather than claim there is nothing to do.
  private(set) var stepsFailed = false

  var isStatusScoreVisible: Bool { isLoadedForAthleteOnScreen && firstRunSignals?.isStatusScoreVisible ?? false }
  var favoriteSchoolName: String? { isLoadedForAthleteOnScreen ? firstRunSignals?.favoriteSchoolName : nil }

  /// The next one to three steps for the athlete's grade; empty until the phase is known.
  var nextSteps: [WhatMattersItem] {
    isPhaseResolvedForAthleteOnScreen ? Array(whatMattersItems.prefix(Self.maxNextSteps)) : []
  }

  /// The pace in words and what would help it most, or `nil` while it must stay hidden.
  var visiblePace: PaceRow.Pace? {
    guard isStatusScoreVisible, let statusScore else { return nil }
    return .init(statusScore)
  }

  /// The athlete's year, or `nil` while it isn't known: neither the freshman default nor the server's placeholder
  /// for a missing graduation year may pass for it.
  var shownPhase: TimelinePhase? {
    guard isPhaseResolvedForAthleteOnScreen, !lacksGraduationYear, currentPhase != .unknown else { return nil }
    return currentPhase
  }

  /// Loaded, and there is no graduation year to work the year out from.
  private var lacksGraduationYear: Bool {
    isPhaseResolvedForAthleteOnScreen && !isGraduationYearOnFile && currentPhase != .committed
  }

  /// Ask for it only when it's clear whose it is: a parent with no athlete selected would save it as their own.
  var needsGraduationYear: Bool {
    lacksGraduationYear && PublicProfileTarget.userId(
      user: authManager.user, selectedAthleteUserId: familyManager.selectedAthlete?.userId) != nil
  }

  /// Everything the Home card renders, decided here so the view only passes it through.
  var summaryCard: NextUpCard.Summary {
    .init(
      phase: shownPhase,
      needsGraduationYear: needsGraduationYear,
      pace: visiblePace,
      favoriteSchoolName: favoriteSchoolName,
      nextSteps: nextSteps,
      stepsUnavailable: !isPhaseResolvedForAthleteOnScreen || stepsFailed
    )
  }

  /// Hidden until the first phase fetch for the athlete on screen settles; then shown either with steps or with the
  /// failure message, and it stays up through every later reload (a retry after a failure included) so the list
  /// doesn't jump. It never waits on the counts request: the score is what stays hidden until that lands.
  var shouldShowNextStepsCard: Bool {
    isPhaseResolvedForAthleteOnScreen
      || hasSettledForAthleteOnScreen
      || (errorMessage != nil && isLoadedForAthleteOnScreen)
  }

  /// The grade tasks' part of the Next up list.
  var nextStepsLoad: DashboardWidgetLoad {
    guard shouldShowNextStepsCard else { return .loading }
    return summaryCard.stepsUnavailable ? .failed : .loaded
  }

  /// Everything stored here (steps, score, signals, error) was loaded for `loadedAthleteId`; after a switch it must
  /// not read as the new athlete's before that athlete's load has reset it.
  private var isLoadedForAthleteOnScreen: Bool { loadedAthleteId == currentAthleteId }

  /// `isPhaseResolved` and the stored steps describe `loadedAthleteId`; the moment the selection moves to someone
  /// else they must read as unresolved, before any new load has had the chance to reset them.
  private var isPhaseResolvedForAthleteOnScreen: Bool {
    isPhaseResolved && isLoadedForAthleteOnScreen
  }

  private var hasSettledForAthleteOnScreen: Bool {
    hasSettledOnce && isLoadedForAthleteOnScreen
  }

  /// Set when a summary fetch fails for `loadedAthleteId` (a success is already `isPhaseResolved`); cleared on a switch.
  private var hasSettledOnce = false

  private static let maxNextSteps = 3
  @ObservationIgnored private var loadedAthleteId: String?

  var isViewingAsParent: Bool { familyManager.isParentViewingAthlete }
  /// Friendly explanation shown when a parent tries an action that stays with the athlete.
  var restrictionNotice: String?
  var currentAthleteId: String? {
    if let athlete = familyManager.selectedAthlete { return athlete.userId }
    return authManager.user?.id
  }

  @ObservationIgnored private var inFlightLoad: (key: String, task: Task<Void, Never>)?
  /// Bumped for every signals request; only the newest one may write, so a slow older answer (a stale 0) can't
  /// overwrite a newer one.
  @ObservationIgnored private var signalsRequestSequence = 0

  /// Decides per load whether phase, status and steps come from one overview request. Off until a view wires the
  /// feature flag, so every other owner of a view model keeps the three routes.
  var isOverviewEnabled: @MainActor () -> Bool = { false }
  /// Off until a view wires the feature flag, as `isOverviewEnabled`.
  var isCacheEnabled: @MainActor () -> Bool = { false }
  private let dashboardCache: DashboardCache
  private let now: @Sendable () -> Date
  /// The steps on screen came from the device and no newer answer has replaced them.
  private(set) var isShowingCachedOverview = false
  private var refusedScope: DashboardCacheScope?
  private let overviewErrorReporter: @MainActor (Error) -> Void
  private let tasksService: any TasksManaging
  private let apiService: any TimelineAPIManaging
  private let preferenceService: any PreferenceManaging
  private let authManager: any AuthManaging
  private let familyManager: FamilyManager
  private let dashboardService: any DashboardManaging

  func useFeatureFlags(_ flags: FeatureFlagStore?) {
    isOverviewEnabled = { flags.isEnabled(.athleteOverview) }
    isCacheEnabled = { flags.isEnabled(.dashboardCache) }
  }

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
    dashboardService: (any DashboardManaging)? = nil,
    overviewErrorReporter: @escaping @MainActor (Error) -> Void = {
      CrashReporting.reportDashboardFallback(.athleteOverview, $0)
    },
    dashboardCache: DashboardCache = .live,
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.dashboardCache = dashboardCache
    self.now = now
    self.overviewErrorReporter = overviewErrorReporter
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
    await coalescing("summary:\(athleteId)") { await self.performSummaryLoad(athleteId: athleteId) }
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
    isLoading = true
    errorMessage = nil
    defer { if isCurrent(athleteId) { isLoading = false } }

    do {
      async let prefsResult = preferenceService.fetchPreferences(category: .player, userId: athleteId) as PlayerDetails?
      async let tasksResult = tasksService.fetchAllTasksWithStatus(athleteId: athleteId)
      async let summaryResult: Void = fetchSummary()

      let prefs = try await prefsResult
      guard isCurrent(athleteId) else { return }
      graduationYear = prefs?.graduationYear
      athleteSport = prefs?.primarySport
      athleteGender = prefs?.gender
      let tasksByGrade = try await tasksResult.mapValues { TimelineTaskSort.sorted($0) }
      guard isCurrent(athleteId) else { return }
      self.tasksByGrade = tasksByGrade
      try await summaryResult

      guard isCurrent(athleteId) else { return }
      if expandedPhaseGrade == nil {
        expandedPhaseGrade = currentPhase.gradeLevel
      }
    } catch {
      logger.error("Failed to load timeline: \(error.localizedDescription)")
      if isCurrent(athleteId) { errorMessage = "Failed to load timeline. Please try again." }
    }
  }

  private func performSummaryLoad(athleteId: String) async {
    isLoading = true
    errorMessage = nil
    defer { if isCurrent(athleteId) { isLoading = false } }

    do {
      try await fetchSummary()
    } catch {
      logger.error("Failed to load timeline summary: \(error.localizedDescription)")
      if isCurrent(athleteId) { errorMessage = "Failed to load timeline. Please try again." }
    }
  }

  /// Drops everything that described another athlete, so a switch (or a failed load) never shows their steps,
  /// phase or score as this athlete's.
  private func resetSummaryIfAthleteChanged() {
    guard loadedAthleteId != currentAthleteId else { return }
    loadedAthleteId = currentAthleteId
    isPhaseResolved = false
    hasSettledOnce = false
    statusScore = nil
    currentTask = nil
    whatMattersItems = []
    stepsFailed = false
    firstRunSignals = nil
    isShowingCachedOverview = false
  }

  /// A load only writes while the athlete it started for is still the one on screen. `coalescing` runs it in an
  /// unstructured Task, so cancelling the view's `.task(id:)` on a switch doesn't stop it landing late.
  private func isCurrent(_ requestedAthleteId: String?) -> Bool {
    currentAthleteId == requestedAthleteId
  }

  /// One fence for the load's read and every refresh (as web's `createRequestFence`): only the newest request may
  /// write, on success and on failure. A failed newest read fails closed (score hidden), as on web.
  private func fetchFirstRunSignals(for requestedAthleteId: String?) async {
    signalsRequestSequence += 1
    let sequence = signalsRequestSequence
    guard let familyUnitId = familyManager.familyUnitId else {
      if isCurrent(requestedAthleteId) { firstRunSignals = nil }
      return
    }
    do {
      let signals = try await dashboardService.fetchFirstRunSignals(familyUnitId: familyUnitId)
      guard isCurrent(requestedAthleteId), sequence == signalsRequestSequence else { return }
      firstRunSignals = signals
    } catch {
      logger.error("first-run signals failed (non-fatal): \(error.localizedDescription)")
      guard isCurrent(requestedAthleteId), sequence == signalsRequestSequence else { return }
      firstRunSignals = nil
    }
  }

  /// A summary load is running or about to: it reads the signals itself.
  var isSummaryLoadInFlight: Bool { isLoading || inFlightLoad != nil }

  /// Re-reads only the coach / conversation counts and favorite school, for when the family adds a coach or
  /// school or logs a conversation. Runs even mid-load: that load may have sent its counts request before the
  /// write, and the newest request wins. Skipped until a load has begun for this athlete, so it can never keep
  /// another athlete's signals.
  func refreshFirstRunSignals() async {
    guard let athleteId = currentAthleteId, loadedAthleteId == athleteId else { return }
    await fetchFirstRunSignals(for: athleteId)
  }

  /// For returning to the screen, where nothing was written: a load in flight already reads fresh counts.
  func refreshFirstRunSignalsIfIdle() async {
    guard !isSummaryLoadInFlight else { return }
    await refreshFirstRunSignals()
  }

  private func fetchSummary() async throws {
    let requestedAthleteId = currentAthleteId
    // Captured now, and not behind the cache switch: a 403 removes this entry, whoever is on screen by then.
    let requestedScope = familyManager.dashboardCacheScope(userId: authManager.user?.id)
    resetSummaryIfAthleteChanged()
    restoreCachedOverview()
    do {
      try await fetchSummaryUnchecked(for: requestedAthleteId, requestedScope: requestedScope)
    } catch {
      if isForbidden(error) { dropCachedOverview(scope: requestedScope, athleteId: requestedAthleteId) }
      // The saved steps beat a blank card.
      if isCurrent(requestedAthleteId), !isShowingCachedOverview {
        isPhaseResolved = false
        hasSettledOnce = true
        // An old pace beside "couldn't load your steps" would read as current.
        statusScore = nil
      }
      throw error
    }
  }

  private func fetchSummaryUnchecked(
    for requestedAthleteId: String?, requestedScope: DashboardCacheScope?
  ) async throws {
    let athleteId = familyManager.selectedAthlete?.userId
    let scope = cacheScope
    async let signalsResult: Void = fetchFirstRunSignals(for: requestedAthleteId)
    let token = await authManager.currentAccessToken()

    let overview = await fetchOverview(
      token: token, athleteId: athleteId, requestedScope: requestedScope, requestedAthleteId: requestedAthleteId)
    guard isCurrent(requestedAthleteId) else { return }
    if let overview {
      show(overview)
      isShowingCachedOverview = false
      refusedScope = nil
      if let scope, scope == cacheScope {
        dashboardCache.save(overview, .overview, scope: scope, savedAt: now())
      }
      await signalsResult
      logger.info("Timeline loaded (overview): phase=\(overview.phase.phase.rawValue)")
      return
    }

    async let phaseResult = apiService.fetchPhase(accessToken: token, athleteId: athleteId)
    async let statusResult = apiService.fetchStatus(accessToken: token, athleteId: athleteId)
    async let whatMattersResult = apiService.fetchWhatMattersNow(accessToken: token, athleteId: athleteId)

    let phaseData = try await phaseResult
    guard isCurrent(requestedAthleteId) else { return }
    apply(phase: phaseData)

    let status = try await statusResult
    guard isCurrent(requestedAthleteId) else { return }
    apply(status: status)

    // Non-fatal: a failing what-matters-now endpoint must not abort the whole timeline load, but the card says
    // the steps are unavailable instead of claiming there is nothing to do.
    let items: [WhatMattersItem]
    var failed = false
    do {
      items = try await whatMattersResult
      isShowingCachedOverview = false
    } catch {
      // A refusal is not a missing list: it takes the same path as one from the other routes.
      if isForbidden(error) { throw error }
      logger.error("what-matters-now failed (non-fatal): \(error.localizedDescription)")
      items = []
      failed = true
    }
    guard isCurrent(requestedAthleteId) else { return }
    if !failed { refusedScope = nil }
    if !(failed && isShowingCachedOverview) { applySteps(items, failed: failed) }

    await signalsResult

    logger.info("Timeline loaded: phase=\(phaseData.phase.rawValue), status=\(status.score)/100")
  }

  private var cacheScope: DashboardCacheScope? {
    guard isCacheEnabled() else { return nil }
    return familyManager.dashboardCacheScope(userId: authManager.user?.id)
  }

  /// The last steps for this athlete, painted while the request runs. Nothing to do once any answer is on screen.
  private func restoreCachedOverview() {
    guard !isPhaseResolved, isOverviewEnabled(), let scope = cacheScope,
          let entry = dashboardCache.load(AthleteOverviewResponse.self, .overview, scope: scope)
    else { return }
    show(entry.value)
    isShowingCachedOverview = true
  }

  private func show(_ overview: AthleteOverviewResponse) {
    apply(phase: overview.phase)
    apply(status: overview.status)
    applySteps(overview.whatMattersNow, failed: false)
  }

  private func isForbidden(_ error: Error) -> Bool {
    if case TimelineAPIError.http(403) = error { return true }
    return false
  }

  /// Access to this athlete was withdrawn: neither the screen nor the device keeps their steps.
  private func dropCachedOverview(scope: DashboardCacheScope?, athleteId: String?) {
    if let scope { dashboardCache.discard(.overview, scope: scope) }
    guard isCurrent(athleteId) else { return }
    refusedScope = scope
    loadedAthleteId = nil
    resetSummaryIfAthleteChanged()
  }

  private func apply(phase phaseData: AthletePhaseResponse) {
    currentPhase = phaseData.phase
    isGraduationYearOnFile = phaseData.graduationYearOnFile ?? true
    milestoneProgress = phaseData.milestoneProgress
    canAdvancePhase = phaseData.canAdvance
  }

  private func apply(status: AthleteStatusResponse) {
    statusScore = StatusScore(score: status.score, label: status.label, breakdown: status.breakdown)
  }

  private func applySteps(_ items: [WhatMattersItem], failed: Bool) {
    whatMattersItems = Array(items.prefix(5))
    currentTask = items.first
    stepsFailed = failed
    // The steps never wait on the counts request; the score stays hidden until it lands.
    isPhaseResolved = true
  }

  /// The overview, or nil when the switch is off or the request failed: the caller then reads the three routes. A
  /// cancelled load says nothing about the server and reports nothing.
  private func fetchOverview(
    token: String?, athleteId: String?, requestedScope: DashboardCacheScope?, requestedAthleteId: String?
  ) async -> AthleteOverviewResponse? {
    guard isOverviewEnabled() else { return nil }
    do {
      return try await apiService.fetchOverview(accessToken: token, athleteId: athleteId)
    } catch {
      if isForbidden(error) { dropCachedOverview(scope: requestedScope, athleteId: requestedAthleteId) }
      if !ViewModelHelpers.isCancellation(error) { overviewErrorReporter(error) }
      return nil
    }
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

    guard !savingTaskIds.contains(taskId) else { return }
    savingTaskIds.insert(taskId)
    defer { savingTaskIds.remove(taskId) }

    replaceTask(task.withStatus(.completed, userId: athleteId))
    completionCount += 1

    do {
      _ = try await tasksService.updateTaskStatus(taskId: taskId, status: .completed, userId: athleteId)
      showSuccessMessage = true

      await refresh()
    } catch {
      logger.error("Failed to mark task complete: \(error.localizedDescription)")
      replaceTask(task)
      errorMessage = "Failed to update task. Please try again."
    }
  }

  private func replaceTask(_ task: TaskWithStatus) {
    tasksByGrade = tasksByGrade.mapValues { $0.map { $0.id == task.id ? task : $0 } }
  }

  func clearSuccessMessage() {
    showSuccessMessage = false
  }

}

extension TimelineViewModel {
  /// True while the server refuses the athlete on screen; another one starts clean.
  var isAccessRefused: Bool {
    guard let refusedScope else { return false }
    return refusedScope == familyManager.dashboardCacheScope(userId: authManager.user?.id)
  }
}

extension TimelineViewModel {
  func grade(ofTask taskId: String) -> Int? {
    tasksByGrade.first { $0.value.contains { $0.id == taskId } }?.key
  }
}

extension TimelineViewModel {
  var coachSchool: FirstCoachSchool? { isLoadedForAthleteOnScreen ? firstRunSignals?.coachSchool : nil }
}
