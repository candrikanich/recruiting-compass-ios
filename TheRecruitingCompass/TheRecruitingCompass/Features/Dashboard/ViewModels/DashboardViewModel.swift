import Foundation
import OSLog
import SwiftUI
import Observation

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "DashboardViewModel")

@Observable
@MainActor
final class DashboardViewModel {

  nonisolated deinit {}

  let writeGate = WriteGate()
  var stats: DashboardStats?
  /// Target athlete's graduation year, sourced from their player preferences. nil until loaded
  /// (or when unset), which surfaces as "--" in the At-a-Glance graduation countdown.
  var graduationYear: Int?
  /// Target athlete's primary sport, sourced from their player preferences. nil until loaded
  /// (or when unset) — sport-aware widgets (e.g. the recruiting calendar) fall back to a
  /// generic "Other" presentation when nil.
  var athleteSport: String?
  /// Target athlete's gender, sourced from their player preferences. nil until loaded (or
  /// when unset).
  var athleteGender: String?
  var widgetVisibility: DashboardWidgetVisibility = .default
  var quickTasks: [QuickTask] = []
  var suggestions: [Suggestion] = []
  /// Suggestions the server still holds back until asked for ("Show N more" releases them).
  var suggestionsPendingCount: Int = 0
  var isSuggestionsLoading = false
  var suggestionsError: String?
  private(set) var isReleasingSuggestions = false
  private(set) var releaseSuggestionsFailed = false
  /// Whose suggestions these are. Another athlete's never count as loaded.
  private var suggestionsOwnerId: String?
  var events: [FullEvent] = []
  var coachesNeedingFollowup: [Coach] = []
  /// All coaches tracked across the family's schools (unfiltered) — needed to
  /// distinguish "no coaches yet" from "caught up" in the follow-up widget's empty state.
  var allCoaches: [Coach] = []
  var allSchools: [School] = []
  /// By id, for the Home Screen widget. Unlike `allSchools`, kept when the coach follow-up card is hidden.
  var schoolNames: [String: String] = [:]
  var metrics: [PerformanceMetric] = []
  var interactionTrends: [InteractionTrend] = []
  /// Most recent interaction of any age; drives the "Last one" line when the 30-day window is empty.
  var interactionTrendsLastDate: Date?
  /// Family-scoped user deadlines, merged into the recruiting-calendar
  /// widget's "Upcoming" list alongside NCAA milestones (see
  /// `RecruitingCalendarWidget.userDeadlines`).
  var deadlines: [Deadline] = []
  var playerDetails: PlayerDetails?
  /// Whether the target athlete has a home location set (`user_preferences`/`location`).
  /// Loaded alongside playerDetails; feeds profileCompleteness.
  var hasHomeLocation = false
  /// Whether the target athlete has at least one video link. Loaded alongside
  /// playerDetails; feeds profileCompleteness.
  var hasHighlightVideo = false
  /// True only after the last `fetchPlayerProfile()` loaded every completeness input without error.
  private var isProfileCompletenessSettled = false
  /// The setup steps the last profile read couldn't check, and whose profile that was.
  private var profileReadFailure: (ownerId: String, steps: Set<NuxChecklistKey>)?

  var unreadableSetupSteps: Set<NuxChecklistKey> {
    var steps: Set<NuxChecklistKey> = isFamilyUnreadable ? [.inviteFamily] : []
    if let profileReadFailure, profileReadFailure.ownerId == targetUserId { steps.formUnion(profileReadFailure.steps) }
    return steps
  }

  var isProfileUnreadable: Bool { profileReadFailure.map { $0.ownerId == targetUserId } ?? false }

  /// A family read failed and the members on hand don't already answer the invite step.
  var isFamilyUnreadable: Bool { familyManager.didLastReadFail && familyManager.familyMembers.count <= 1 }

  func reloadFamily() async { await familyManager.loadFamilyData(forceFresh: true) }
  var recommendations: [SchoolRecommendation] = []
  /// Catalog keys added from the recommendations widget, with when they were added. The web API caches
  /// recommendations per athlete for 2 minutes and iOS inserts schools straight into Supabase (no cache
  /// bust), so a refetch inside that window would bring a just-added school back. Entries expire with the
  /// cache so a school that is later deleted can be recommended again.
  private var addedRecommendationKeys: [String: Date] = [:]
  private static let recommendationsCacheTTL: TimeInterval = 120
  private static let recommendationsLimit = 6
  /// Server-side cap on `limit` for `/api/schools/recommendations`.
  private static let recommendationsMaxLimit = 12
  var isLoading = false
  var isLoggingOut = false
  var errorMessage: String?

  /// Bumped at the start of each `fetchDashboardData()` call so a superseded fetch's
  /// `defer` (or cancellation branch) can detect it's no longer current and skip
  /// mutating `isLoading`/`errorMessage` out from under the newer fetch.
  private var fetchGeneration = 0

  /// How long a completed load stays fresh for passive triggers (the view reappearing); explicit triggers —
  /// pull-to-refresh, a mutation, an athlete switch — always reload.
  static let freshnessWindow: TimeInterval = 60
  /// Home stays loaded while the app is suspended, for days at a time. Longer than the window above because
  /// people come back far more often than Home changes, but the Home Screen widget needs it to happen.
  static let foregroundFreshnessWindow: TimeInterval = 86_400

  /// The load in flight, so a passive trigger can join it and an explicit one can replace it.
  private var loadTask: Task<Void, Never>?
  /// Whose data `loadTask` is loading.
  private var loadTaskKey: String?
  /// Who and what the last completed load was for; a different athlete or family is never "fresh".
  private var lastLoadedKey: String?
  private(set) var lastLoadedAt: Date?
  private var lastFetchStartedAt: Date?
  /// When the oldest realtime event not yet answered by a refresh arrived.
  private var pendingRealtimeEventAt: Date?
  /// Stats failed to load. Only the stat cards depend on them, so the widgets still render.
  var statsLoadFailed = false
  /// Coaches needing follow-up / all coaches, when the summary RPC supplied only a page of them. nil = count `coaches`.
  var coachFollowupTotal: Int?
  var coachTotal: Int?
  /// Decides per load whether the body comes from `dashboard_summary_v1`. Off until the view wires the feature flag,
  /// so every other owner of a view model keeps the per-table reads.
  var isSummaryRPCEnabled: @MainActor () -> Bool = { false }
  /// Set after the first RPC failure so a persistent outage is reported once, not on every load.
  var hasReportedSummaryFailure = false
  let summaryService: any DashboardSummaryFetching
  let summaryErrorReporter: @MainActor (Error) -> Void
  /// Off until the view wires the feature flag, so no other owner of a view model reads or writes the device cache.
  var isCacheEnabled: @MainActor () -> Bool = { false }
  /// Set while the dashboard on screen is the saved one.
  var cacheNote: DashboardCacheNote?
  var cacheNoteScope: DashboardCacheScope?
  /// Who the server last refused, and in which load.
  var accessRefusal: (scope: DashboardCacheScope, generation: Int)?
  let dashboardCache: DashboardCache
  let announcer: any AccessibilityAnnouncing
  var currentDate: Date { now() }

  func dismissError() {
    errorMessage = nil
  }
  var logoutErrorMessage: String?
  var lastUpdated: Date?

  let authManager: any AuthManaging
  private let dashboardService: any DashboardManaging
  private let taskStorage: QuickTaskStorage
  let familyManager: FamilyManager
  private let preferenceService: any PreferenceManaging
  private let recommendationService: any SchoolRecommendationManaging
  private let deadlinesService: any DeadlinesManaging
  private let videoLinksService: any VideoLinksManaging
  private let schoolsService: any SchoolsManaging
  private let now: @Sendable () -> Date

  /// The user whose recruiting data the dashboard shows. When a parent is
  /// viewing an athlete, events/metrics/offers belong to the athlete (interactions are family-wide);
  /// quick tasks stay keyed to the signed-in user (they are a personal,
  /// device-local list).
  private var targetUserId: String? {
    familyManager.selectedAthlete?.userId ?? authManager.user?.id
  }

  var userEmail: String {
    authManager.user?.email ?? "Unknown"
  }

  var userFirstName: String {
    guard let email = authManager.user?.email else { return "User" }
    return email.components(separatedBy: "@").first?.capitalized ?? "User"
  }

  var isEmpty: Bool {
    guard let stats = stats else { return true }
    return stats.schoolCount == 0 && stats.coachCount == 0 && stats.interactionCount == 0
  }

  /// Widgets render once the stats say the family has data, or when the stats failed and can't say otherwise.
  var showsWidgets: Bool { statsLoadFailed || !isEmpty }

  /// The action items' part of the Next up list. Turned off in Dashboard settings, there is nothing to wait for.
  var suggestionsLoad: DashboardWidgetLoad {
    guard widgetVisibility.widgets.actionItems else { return .loaded }
    guard let suggestionsOwnerId, suggestionsOwnerId == targetUserId else { return .loading }
    return suggestionsError == nil ? .loaded : .failed
  }

  // MARK: - Empty widgets

  /// Per-widget fetch outcome. A missing entry means "still loading", so a widget is never judged empty
  /// before its own read finished and a failed read is never mistaken for "no data".
  var widgetLoads: [DashboardWidgetID: DashboardWidgetLoad] = [:]
  /// Reported by the recent-activity widget, which owns its own feed; nil while that feed is loading or failed.
  private var recentActivityIsEmpty: Bool?

  func setRecentActivityEmpty(_ isEmpty: Bool?) { recentActivityIsEmpty = isEmpty }

  func markWidget(_ id: DashboardWidgetID, _ load: DashboardWidgetLoad) { widgetLoads[id] = load }

  /// A cancelled read says nothing about the data, so it leaves the previous outcome in place.
  private func markFailed(_ id: DashboardWidgetID, _ error: Error) {
    if !ViewModelHelpers.isCancellation(error) { markWidget(id, .failed) }
  }

  var widgetEmptiness: DashboardWidgetEmptiness {
    var loads = widgetLoads
    loads[.atAGlance] = statsLoadFailed ? .failed : (stats != nil ? .loaded : .loading)
    loads[.recentActivity] = recentActivityIsEmpty == nil ? .loading : .loaded
    return DashboardWidgetEmptiness(
      loads: loads,
      counts: [
        .coachFollowup: coachFollowupTotal ?? coachesNeedingFollowup.count,
        .upcomingEvents: events.count,
        .atAGlance: isEmpty ? 0 : 1,
        .performance: metrics.count,
        .interactionTrends: interactionTrends.count + (interactionTrendsLastDate == nil ? 0 : 1),
        .recentActivity: recentActivityIsEmpty == true ? 0 : 1
      ]
    )
  }

  func isWidgetEmpty(_ id: DashboardWidgetID) -> Bool { widgetEmptiness.isEmpty(id) }

  /// Visible widgets that loaded with nothing to show: the dashboard skips them and shows one hint instead.
  var widgetsHiddenForEmpty: Set<DashboardWidgetID> {
    widgetEmptiness.hiddenForEmpty(visibility: widgetVisibility.widgets)
  }

  var isViewingAthlete: Bool {
    familyManager.isParentViewingAthlete
  }

  /// Whose Next up list is on screen; a new one starts collapsed.
  var nextUpOwnerId: String? { targetUserId }

  var actingUserId: String { authManager.user?.id ?? "" }
  var currentFamilyUnitId: String? { FamilyUnitID.normalized(familyManager.currentMember?.familyUnitId) }

  var selectedAthleteName: String {
    if let athlete = familyManager.selectedAthlete {
      return athlete.user?.fullName ?? "Athlete"
    }
    return "Athlete"
  }

  /// Profile completeness (0.0–1.0) derived from playerDetails. Falls back to 0 when
  /// details haven't loaded yet.
  var profileCompleteness: Double {
    playerDetails?.completenessScore(hasHighlightVideo: hasHighlightVideo, hasHomeLocation: hasHomeLocation) ?? 0
  }

  /// `profileCompleteness`, or nil while its inputs are loading or after any of them failed (a
  /// cancelled fetch reads as 0%). Anything that persists completeness must use this, not the
  /// display value, or a half-loaded dashboard clears the saved "profile complete" timestamp.
  var settledProfileCompleteness: Double? {
    isProfileCompletenessSettled ? profileCompleteness : nil
  }

  #if DEBUG
  var truncatedSessionToken: String {
    // swiftlint:disable:next saved_access_token
    guard let token = authManager.session?.accessToken else {
      return "No session"
    }
    let truncationLength = min(20, token.count)
    return String(token.prefix(truncationLength)) + "..."
  }
  #endif

  init(
    authManager: (any AuthManaging)? = nil,
    dashboardService: (any DashboardManaging)? = nil,
    taskStorage: QuickTaskStorage? = nil,
    familyManager: FamilyManager? = nil,
    preferenceService: (any PreferenceManaging)? = nil,
    recommendationService: (any SchoolRecommendationManaging)? = nil,
    deadlinesService: (any DeadlinesManaging)? = nil,
    videoLinksService: (any VideoLinksManaging)? = nil,
    schoolsService: (any SchoolsManaging)? = nil,
    summaryService: (any DashboardSummaryFetching)? = nil,
    summaryErrorReporter: @escaping @MainActor (Error) -> Void = { CrashReporting.reportDashboardSummaryFailure($0) },
    dashboardCache: DashboardCache = .live,
    announcer: (any AccessibilityAnnouncing)? = nil,
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.authManager = authManager ?? AuthManager.shared
    self.dashboardService = dashboardService ?? DashboardServiceImpl(supabaseManager: .shared)
    self.taskStorage = taskStorage ?? UserDefaultsTaskStorage()
    self.familyManager = familyManager ?? .shared
    self.preferenceService = preferenceService ?? PreferenceServiceImpl(supabaseManager: .shared)
    self.recommendationService = recommendationService ?? SchoolRecommendationServiceImpl(supabaseManager: .shared)
    self.deadlinesService = deadlinesService ?? DeadlinesServiceImpl(supabaseManager: .shared)
    self.videoLinksService = videoLinksService ?? VideoLinksServiceImpl(supabaseManager: .shared)
    self.schoolsService = schoolsService ?? SchoolsFactory.makeRepository()
    self.summaryService = summaryService ?? DashboardSummaryServiceImpl(supabaseManager: .shared)
    self.summaryErrorReporter = summaryErrorReporter
    self.dashboardCache = dashboardCache
    self.announcer = announcer ?? AccessibilityAnnouncer()
    self.now = now
  }

  /// Loads everything, replacing a load already in flight. Use after something changed the data; the view's
  /// own appearance uses `loadIfStale()`.
  func fetchDashboardData() async {
    loadTask?.cancel()
    lastFetchStartedAt = now()
    let task = Task { await performFetch() }
    loadTask = task
    loadTaskKey = currentLoadKey
    await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    if loadTask == task { loadTask = nil }
  }

  /// The view's `.task`: joins a load in flight and skips one entirely while the last load is fresh. A load for
  /// another athlete, or one already cancelled, is replaced: joining it would leave this athlete never loaded.
  func loadIfStale(after window: TimeInterval = freshnessWindow) async {
    if let loadTask, loadTaskKey == currentLoadKey, !loadTask.isCancelled {
      await loadTask.value
      return
    }
    if let lastLoadedAt, lastLoadedKey == currentLoadKey,
       now().timeIntervalSince(lastLoadedAt) < window {
      return
    }
    await fetchDashboardData()
  }

  /// Pull-to-refresh: the one path that re-reads the family (a removal or role change made elsewhere) and
  /// always reloads, whatever the freshness window says.
  func refresh() async {
    await familyManager.loadFamilyData()
    await fetchDashboardData()
  }

  func noteRealtimeEvent() {
    if pendingRealtimeEventAt == nil { pendingRealtimeEventAt = now() }
  }

  /// Answers the realtime events noted since the last refresh with one load. A load that started after the
  /// first event already includes it, so that one (or the load still running) is joined instead of repeated.
  func refreshAfterRealtimeEvents() async {
    guard let since = pendingRealtimeEventAt else { return }
    pendingRealtimeEventAt = nil
    if let lastFetchStartedAt, lastFetchStartedAt >= since {
      if let loadTask { await loadTask.value }
      return
    }
    await fetchDashboardData()
  }

  func isCurrentFetch(_ generation: Int) -> Bool { fetchGeneration == generation }

  private var currentLoadKey: String {
    "\(targetUserId ?? "")|\(familyManager.familyUnitId ?? "")"
  }

  private func performFetch() async {
    guard let userId = authManager.user?.id else {
      errorMessage = "User not authenticated"
      return
    }

    let targetUserId = familyManager.selectedAthlete?.userId ?? userId

    guard let familyUnitId = familyManager.familyUnitId else {
      // Unreachable behind the family-required gate; the empty state only covers a load that raced it.
      logger.debug("No family unit for user \(userId), showing empty stats")
      stats = DashboardStats(
        coachCount: 0,
        schoolCount: 0,
        interactionCount: 0,
        totalOffers: 0,
        acceptedOffers: 0,
        acceptanceRate: nil
      )
      lastUpdated = Date.now
      loadQuickTasks()
      await fetchWidgetVisibility()
      await fetchVisibleWidgets(familyUnitId: nil)
      return
    }

    logger.debug("fetchDashboardData - familyUnitId: \(familyUnitId), targetUserId: \(targetUserId)")

    fetchGeneration += 1
    let myGeneration = fetchGeneration
    let key = currentLoadKey
    // Another athlete or family has its own data: forget what the last one loaded. A plain refresh keeps it so
    // a widget doesn't flip between hidden and its placeholder while the same data reloads.
    if key != lastLoadedKey { widgetLoads = [:] }

    isLoading = true
    errorMessage = nil
    statsLoadFailed = false
    let requestScope = requestedCacheScope
    restoreCachedSummary(isAlreadyShown: key == lastLoadedKey)

    defer {
      // A superseded fetch's defer must not clear isLoading for a newer, still-running fetch.
      if fetchGeneration == myGeneration {
        isLoading = false
      }
    }

    let summary = startSummaryLoad(familyUnitId: familyUnitId, requestScope: requestScope, generation: myGeneration)
    defer { summary?.cancel() }

    // Widgets only need the visibility preferences, not the stats, so both run at once and a stats failure
    // leaves the widgets alone.
    async let widgets: Void = loadWidgets(familyUnitId: familyUnitId, summary: summary)
    var statsLoaded = false
    let body = await summaryBody(summary, generation: myGeneration)
    if let body {
      stats = body.stats
      lastUpdated = Date.now
      statsLoaded = true
    } else {
      statsLoaded = await loadStats(
        familyUnitId: familyUnitId, userId: targetUserId, requestScope: requestScope, generation: myGeneration)
    }
    if statsLoaded, fetchGeneration == myGeneration { noteFreshLoad(fromSummary: body != nil) }
    await widgets

    if statsLoaded, !Task.isCancelled, fetchGeneration == myGeneration {
      lastLoadedAt = now()
      lastLoadedKey = key
    }
  }

  private func loadWidgets(familyUnitId: String, summary: SummaryLoad? = nil) async {
    await fetchWidgetVisibility()
    loadQuickTasks()
    await fetchVisibleWidgets(familyUnitId: familyUnitId, summary: summary)
  }

  private func loadStats(
    familyUnitId: String, userId: String, requestScope: DashboardCacheScope?, generation: Int
  ) async -> Bool {
    do {
      stats = try await dashboardService.fetchStats(familyUnitId: familyUnitId, userId: userId)
      lastUpdated = Date.now
      return true
    } catch let error where ViewModelHelpers.isCancellation(error) {
      // Superseded by a newer fetch (pull-to-refresh racing the view's .task), or the view's .task was
      // cancelled by a push / tab switch — either way this fetch doesn't own the result.
      logger.debug("fetchDashboardData cancelled, superseded by a newer fetch")
      return false
    } catch {
      logger.error("Failed to load dashboard data: \(error.localizedDescription)")
      // Before the generation check: a superseded request's refusal still removes its saved copy.
      dropDashboardIfAccessDenied(error, requestedFor: requestScope, generation: generation)

      guard fetchGeneration == generation else {
        // A newer fetch superseded this one; don't clobber its in-progress or completed state.
        return false
      }

      // A failed refresh must not replace the saved dashboard with an error or zeros.
      if keepCachedDashboardAfterFailure() { return false }

      statsLoadFailed = true
      errorMessage = "Couldn't load Home. Pull to refresh."

      #if DEBUG
      logger.warning("Using empty stats for development")
      stats = DashboardStats(
        coachCount: 0,
        schoolCount: 0,
        interactionCount: 0,
        totalOffers: 0,
        acceptedOffers: 0,
        acceptanceRate: nil
      )
      lastUpdated = Date.now
      #endif
      return false
    }
  }

  /// Widget payloads only. Stats already ran; skip hidden widgets so we don't
  /// download events/metrics/schools the UI will not render.
  private func fetchVisibleWidgets(familyUnitId: String?, summary: SummaryLoad? = nil) async {
    let widgets = widgetVisibility.widgets

    async let suggestionsTask: Void = fetchSuggestionsIfNeeded(widgets.actionItems)
    async let bodyTask: Void = loadBodyWidgets(familyUnitId: familyUnitId, summary: summary)
    // Always fetch profile — NUX completeness card needs it even when calendar/at-a-glance are off
    async let profileTask: Void = fetchPlayerProfileIfNeeded(true)
    async let recommendationsTask: Void = fetchRecommendations()
    async let deadlinesTask: Void = fetchDeadlinesIfNeeded(
      widgets.recruitingCalendar && familyUnitId != nil, familyUnitId: familyUnitId
    )
    _ = await (
      suggestionsTask, bodyTask, profileTask, recommendationsTask, deadlinesTask
    )
  }

  private func fetchSuggestionsIfNeeded(_ needed: Bool) async {
    guard needed else {
      suggestions = []
      suggestionsPendingCount = 0
      widgetLoads[.actionItems] = nil
      return
    }
    await fetchSuggestions()
  }

  func fetchEventsIfNeeded(_ needed: Bool) async {
    guard needed else {
      events = []
      widgetLoads[.upcomingEvents] = nil
      return
    }
    await fetchEvents()
  }

  func fetchMetricsIfNeeded(_ needed: Bool) async {
    guard needed else {
      metrics = []
      widgetLoads[.performance] = nil
      return
    }
    await fetchMetrics()
  }

  func fetchTrendsIfNeeded(_ needed: Bool) async {
    guard needed else {
      interactionTrends = []
      interactionTrendsLastDate = nil
      widgetLoads[.interactionTrends] = nil
      return
    }
    await fetchInteractionTrends()
  }

  func fetchCoachesFollowupIfNeeded(_ needed: Bool) async {
    guard needed else {
      coachesNeedingFollowup = []
      allCoaches = []
      allSchools = []
      coachFollowupTotal = nil
      coachTotal = nil
      widgetLoads[.coachFollowup] = nil
      return
    }
    await fetchCoachesFollowup()
  }

  private func fetchPlayerProfileIfNeeded(_ needed: Bool) async {
    guard needed else { return }
    await fetchPlayerProfile()
  }

  private func fetchDeadlinesIfNeeded(_ needed: Bool, familyUnitId: String?) async {
    guard needed, let familyUnitId else {
      deadlines = []
      return
    }
    do {
      deadlines = try await deadlinesService.fetchDeadlines(familyUnitId: familyUnitId)
    } catch {
      logger.warning("Failed to load deadlines: \(error.localizedDescription)")
    }
  }

  func loadQuickTasks() {
    guard let userId = authManager.user?.id else { return }
    do {
      quickTasks = try taskStorage.loadTasks(forUserId: userId)
    } catch {
      errorMessage = "Failed to load tasks: \(error.localizedDescription)"
    }
  }

  func addTask(_ text: String) {
    let newTask = QuickTask(text: text)
    quickTasks.insert(newTask, at: 0)
    saveQuickTasks()
  }

  func toggleTaskCompletion(_ taskId: String) {
    guard let index = quickTasks.firstIndex(where: { $0.id == taskId }) else { return }
    quickTasks[index].isCompleted.toggle()
    saveQuickTasks()
  }

  func deleteTask(_ taskId: String) {
    quickTasks.removeAll { $0.id == taskId }
    saveQuickTasks()
  }

  func clearCompletedTasks() {
    quickTasks.removeAll { $0.isCompleted }
    saveQuickTasks()
  }

  private func saveQuickTasks() {
    guard let userId = authManager.user?.id else { return }
    do {
      try taskStorage.saveTasks(quickTasks, forUserId: userId)
    } catch {
      errorMessage = "Failed to save tasks: \(error.localizedDescription)"
    }
  }

  func fetchSuggestions() async {
    // "Try again" and a release reach here too, and neither may bring back what was turned off.
    guard widgetVisibility.widgets.actionItems else { return }
    let ownerId = targetUserId
    if suggestionsOwnerId != ownerId {
      suggestions = []
      suggestionsPendingCount = 0
      suggestionsOwnerId = nil
      releaseSuggestionsFailed = false
    }
    isSuggestionsLoading = true
    defer { isSuggestionsLoading = false }
    do {
      let result = try await requestSuggestions()
      guard ownerId == targetUserId else { return }
      suggestions = result.suggestions.sorted { $0.urgency.sortWeight < $1.urgency.sortWeight }
      suggestionsPendingCount = result.pendingCount
      suggestionsError = nil
      suggestionsOwnerId = ownerId
      markWidget(.actionItems, .loaded)
    } catch let error where ViewModelHelpers.isCancellation(error) {
      logger.debug("fetchSuggestions cancelled")
    } catch {
      logger.warning("Failed to load suggestions: \(error.localizedDescription)")
      guard ownerId == targetUserId else { return }
      suggestionsError = "Couldn't load action items. Pull to refresh."
      suggestionsOwnerId = ownerId
      markWidget(.actionItems, .failed)
    }
  }

  private func requestSuggestions() async throws -> (suggestions: [Suggestion], pendingCount: Int) {
    let athleteId = familyManager.selectedAthlete?.userId
    do {
      return try await dashboardService.fetchSuggestions(
        location: "dashboard", athleteId: athleteId, accessToken: authManager.currentAccessToken())
    } catch let error as SuggestionsAPIError where error == .unauthorized {
      // Token may be expired; refresh session once and retry with new access token (JWT)
      _ = try await authManager.refreshSession()
      logger.debug("Retrying suggestions after session refresh")
      return try await dashboardService.fetchSuggestions(
        location: "dashboard", athleteId: athleteId, accessToken: authManager.currentAccessToken())
    }
  }

  /// Releases the next queued suggestions into the list.
  func releaseQueuedSuggestions() async {
    guard !isReleasingSuggestions else { return }
    let ownerId = targetUserId
    isReleasingSuggestions = true
    releaseSuggestionsFailed = false
    defer { isReleasingSuggestions = false }
    do {
      try await dashboardService.releaseQueuedSuggestions(
        athleteId: familyManager.selectedAthlete?.userId, accessToken: authManager.currentAccessToken())
      guard ownerId == targetUserId else { return }
      await fetchSuggestions()
      if ownerId == targetUserId { releaseSuggestionsFailed = suggestionsError != nil }
    } catch {
      logger.warning("Failed to release suggestions: \(error.localizedDescription)")
      if ownerId == targetUserId { releaseSuggestionsFailed = true }
    }
  }

  func dismissSuggestion(_ id: String) async {
    let token = await authManager.currentAccessToken()
    do {
      try await dashboardService.dismissSuggestion(id: id, accessToken: token)
      suggestions.removeAll { $0.id == id }
    } catch let err as SuggestionsAPIError {
      errorMessage = err.errorDescription
    } catch {
      errorMessage = "Failed to dismiss suggestion"
    }
  }

  func completeSuggestion(_ id: String) async {
    let token = await authManager.currentAccessToken()
    do {
      try await dashboardService.completeSuggestion(id: id, accessToken: token)
      suggestions.removeAll { $0.id == id }
    } catch let err as SuggestionsAPIError {
      errorMessage = err.errorDescription
    } catch {
      errorMessage = "Failed to complete suggestion"
    }
  }

  func fetchEvents() async {
    guard let userId = targetUserId else { return }
    do {
      events = try await dashboardService.fetchEvents(
        userId: userId, startingOnOrAfter: LocalDateString.today(now: now()), limit: 10
      )
      markWidget(.upcomingEvents, .loaded)
    } catch {
      logger.warning("Failed to load events: \(error.localizedDescription)")
      markFailed(.upcomingEvents, error)
    }
  }

  /// The summary's totals go only once these reads have rows to count instead, so a failed refresh keeps them.
  private func clearCoachTotals() {
    coachFollowupTotal = nil
    coachTotal = nil
  }

  func fetchCoachesFollowup() async {
    guard let familyUnitId = familyManager.familyUnitId else {
      clearCoachTotals()
      coachesNeedingFollowup = []
      allCoaches = []
      allSchools = []
      markWidget(.coachFollowup, .loaded)
      return
    }
    do {
      let schools = try await dashboardService.fetchSchools(familyUnitId: familyUnitId)
      allSchools = schools
      schoolNames = Self.names(of: schools)
      let schoolIds = schools.map(\.id)
      guard !schoolIds.isEmpty else {
        clearCoachTotals()
        coachesNeedingFollowup = []
        allCoaches = []
        markWidget(.coachFollowup, .loaded)
        return
      }
      let coaches = try await dashboardService.fetchCoaches(schoolIds: schoolIds)
      clearCoachTotals()
      allCoaches = coaches
      coachesNeedingFollowup = CoachFollowup.stale(coaches, asOf: Date.now)
      markWidget(.coachFollowup, .loaded)
    } catch {
      logger.warning("Failed to load coaches follow-up: \(error.localizedDescription)")
      markFailed(.coachFollowup, error)
    }
  }

  func fetchMetrics() async {
    guard let userId = targetUserId else { return }
    do {
      metrics = try await dashboardService.fetchMetrics(userId: userId, limit: 10)
      markWidget(.performance, .loaded)
    } catch {
      logger.warning("Failed to load metrics: \(error.localizedDescription)")
      markFailed(.performance, error)
    }
  }

  func fetchInteractionTrends() async {
    guard let familyUnitId = familyManager.familyUnitId else { return }
    do {
      let now = Date.now
      let windowStart = InteractionTrendWindow.windowStart(now: now)
      let inWindow = try await dashboardService.fetchInteractions(familyUnitId: familyUnitId, since: windowStart)
      let summary = InteractionTrendWindow.summarize(inWindow, now: now)
      interactionTrends = summary.trends
      if summary.trends.isEmpty {
        // Only needed for the "Last one: <date>" line; ordered by occurred_at so backdated rows don't win.
        let latest = try await dashboardService.fetchLatestInteraction(familyUnitId: familyUnitId)
        interactionTrendsLastDate = latest?.displayDate
      } else {
        interactionTrendsLastDate = summary.lastInteractionDate
      }
      markWidget(.interactionTrends, .loaded)
    } catch {
      logger.warning("Failed to load interaction trends: \(error.localizedDescription)")
      markFailed(.interactionTrends, error)
    }
  }

  func fetchWidgetVisibility() async {
    do {
      if let saved: DashboardWidgetVisibility = try await preferenceService.fetchPreferences(category: .dashboard) {
        widgetVisibility = saved
      }
    } catch {
      logger.debug("Could not load widget visibility, using defaults: \(error.localizedDescription)")
    }
  }

  /// Loads the target athlete's graduation year, primary sport, and gender from their player
  /// preferences. Player prefs are keyed to the user, not a family unit, so this works before
  /// any family exists. Errors are tolerated (leaves fields nil — the countdown shows "--" and
  /// sport-aware widgets fall back to a generic presentation), mirroring fetchWidgetVisibility.
  func fetchPlayerProfile() async {
    guard let userId = targetUserId else { return }
    isProfileCompletenessSettled = false
    async let detailsRead = readPlayerDetails(userId: userId)
    async let locationRead = readHomeLocation(userId: userId)
    async let videoRead = readHasHighlightVideo(userId: userId)
    let (details, location, hasVideo) = await (detailsRead, locationRead, videoRead)

    if let details {
      playerDetails = details.value
      graduationYear = details.value?.graduationYear
      athleteSport = details.value?.primarySport
      athleteGender = details.value?.gender
    }
    hasHomeLocation = location ?? false
    hasHighlightVideo = hasVideo ?? false
    isProfileCompletenessSettled = details != nil && location != nil && hasVideo != nil
    // A cancelled read says nothing about the data.
    guard !Task.isCancelled else { return }
    var unreadable: Set<NuxChecklistKey> = []
    if details == nil { unreadable.formUnion([.sport, .academics]) }
    if !isProfileCompletenessSettled { unreadable.insert(.profile80) }
    profileReadFailure = unreadable.isEmpty ? nil : (userId, unreadable)
  }

  /// The three completeness reads are independent; each returns nil on failure (logged, tolerated).
  private struct Loaded<Value: Sendable>: Sendable { let value: Value }

  private func readPlayerDetails(userId: String) async -> Loaded<PlayerDetails?>? {
    do {
      let details: PlayerDetails? = try await preferenceService.fetchPreferences(category: .player, userId: userId)
      return Loaded(value: details)
    } catch {
      logger.debug("Could not load graduation year/sport/gender: \(error.localizedDescription)")
      return nil
    }
  }

  private func readHomeLocation(userId: String) async -> Bool? {
    do {
      let location: HomeLocation? = try await preferenceService.fetchPreferences(category: .location, userId: userId)
      return location?.isSet ?? false
    } catch {
      logger.debug("Could not load home location for completeness: \(error.localizedDescription)")
      return nil
    }
  }

  private func readHasHighlightVideo(userId: String) async -> Bool? {
    do {
      return try await videoLinksService.hasVideoLink(userId: userId)
    } catch {
      logger.debug("Could not load video links for completeness: \(error.localizedDescription)")
      return nil
    }
  }

  func fetchRecommendations() async {
    guard let userId = targetUserId else { return }
    do {
      let cutoff = now().addingTimeInterval(-Self.recommendationsCacheTTL)
      addedRecommendationKeys = addedRecommendationKeys.filter { $0.value > cutoff }
      // Over-fetch by the hidden count so a stale list still fills the widget.
      let limit = min(Self.recommendationsLimit + addedRecommendationKeys.count, Self.recommendationsMaxLimit)
      let fetched = try await recommendationService.fetchRecommendations(athleteId: userId, limit: limit)
      recommendations = Array(
        fetched.filter { addedRecommendationKeys[$0.catalogKey] == nil }.prefix(Self.recommendationsLimit)
      )
    } catch {
      logger.warning("Failed to load recommendations: \(error.localizedDescription)")
    }
  }

  func addRecommendedSchool(_ recommendation: SchoolRecommendation) async {
    guard await !writeGate.blocksWrite() else { return }
    guard let userId = authManager.user?.id else { return }
    do {
      let request = try SchoolCreateRequest.from(
        recommendation: recommendation, userId: userId, familyUnitId: familyManager.familyUnitId
      )
      _ = try await schoolsService.createSchool(request: request)
      addedRecommendationKeys[recommendation.catalogKey] = now()
      recommendations.removeAll { $0.id == recommendation.id }
      await fetchDashboardData()
    } catch let error as FamilyUnitID.MissingError {
      logger.warning("Refusing to add recommended school: \(error.localizedDescription)")
      errorMessage = error.localizedDescription
    } catch {
      logger.warning("Failed to add recommended school: \(error.localizedDescription)")
      errorMessage = await writeGate.explanation(for: error) ?? "Couldn't add school. Please try again."
    }
  }

  func dismissRecommendation(_ recommendation: SchoolRecommendation) async {
    guard await !writeGate.blocksWrite() else { return }
    guard let userId = targetUserId else { return }
    recommendations.removeAll { $0.id == recommendation.id }
    do {
      try await recommendationService.dismissRecommendation(catalogKey: recommendation.catalogKey, athleteId: userId)
    } catch {
      logger.warning("Failed to dismiss recommendation: \(error.localizedDescription)")
    }
  }

  func logout() async {
    isLoggingOut = true
    logoutErrorMessage = nil
    defer { isLoggingOut = false }

    do {
      try await authManager.logout()
    } catch {
      logoutErrorMessage = "Failed to log out. Please try again."
    }
  }

}
