import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "EventDetailViewModel"
)

@Observable
@MainActor
final class EventDetailViewModel {

  nonisolated deinit {}

  // MARK: - State

  var event: FullEvent?
  var metrics: [PerformanceMetric] = []
  var isLoading = false
  var errorMessage: String?
  var isNotFound = false
  var shouldDismiss = false

  // MARK: - Sheet State

  var showEditSheet = false
  var showQuickLogSheet = false {
    didSet { if showQuickLogSheet, !oldValue { interactionRetryID = InteractionCreateRequest.newID() } }
  }
  var showDeleteConfirmation = false
  var showMetricForm = false

  // MARK: - Edit State

  var editData = EditEventData()
  var isSaving = false

  // MARK: - Interaction State

  var interactionData = InteractionData()
  var isLoggingInteraction = false
  /// The coach this log is about, or nil for the event's school in general.
  var interactionCoach: Coach?
  private(set) var interactionRetryID = InteractionCreateRequest.newID()

  // MARK: - Metric State

  var newMetricData = NewMetricData()
  var isSavingMetric = false
  /// Why the typed result can't be saved.
  var metricProblem: String?
  /// The athlete's `primary_sport`, which decides the metrics on offer.
  private(set) var sport: String?
  private var hasLookedUpSport = false
  /// Nil until the sport is looked up, so a baseball athlete never sees the general guide first.
  var whatToExpect: WhatToExpect.Guide? {
    guard hasLookedUpSport, let event else { return nil }
    return WhatToExpect.guide(forEventType: event.type, sport: sport)
  }

  // MARK: - Coach State

  var coachesState = CoachesState.loading
  var familyCoaches: [Coach] = []
  var listedSchools: [ListedSchool] = []
  var schoolNames: [String: String] = [:]
  var metCoachIds: Set<String> = []
  /// Everything logged with a coach about this event.
  var contacts: [EventContact] = []
  /// The follow-up being written.
  var followUp: QuickCommunicationContext?
  var isUpdatingCoaches = false
  /// The school a new coach is being added to.
  var newCoachSchool: SchoolCoaches?

  // MARK: - Delete State

  var isDeleting = false

  // MARK: - Success/Toast

  var successMessage: String?
  var showSuccessToast = false

  // MARK: - Export

  var exportFileURL: URL?

  // MARK: - Haptic Triggers

  var hapticSuccessTrigger = 0
  var hapticErrorTrigger = 0
  var hapticWarningTrigger = 0

  // MARK: - Dependencies

  let writeGate = WriteGate()
  let steps: EventStepsViewModel

  let eventsService: any EventsManaging
  let familyManager: FamilyManager
  let authManager: any AuthManaging
  private let exportService = MetricsExportService()
  let eventId: String

  // MARK: - Computed

  /// The user whose event data we read/write. When a parent is viewing an
  /// athlete, events and metrics belong to the athlete (mirrors web +
  /// OffersListViewModel); otherwise the logged-in user's own id.
  var userId: String? {
    familyManager.selectedAthlete?.userId ?? authManager.user?.id
  }

  var formattedDateRange: String {
    guard let event else { return "" }
    return DateFormatting.isoDateRangeString(from: event.startDate, to: event.endDate)
  }

  var formattedLocation: String? {
    guard let event else { return nil }
    var parts: [String] = []
    if let city = event.city, !city.isEmpty { parts.append(city) }
    if let state = event.state, !state.isEmpty { parts.append(state) }
    return parts.isEmpty ? nil : parts.joined(separator: ", ")
  }

  var hasLocation: Bool {
    guard let event else { return false }
    return !(event.address ?? "").isEmpty || !(event.city ?? "").isEmpty
  }

  var eventTypeDisplay: String {
    guard let event else { return "" }
    return EventType(rawValue: event.type)?.displayName ?? event.type
  }

  var formattedCost: String? {
    guard let event, let cost = event.cost else { return nil }
    return cost == 0 ? "Free" : cost.formatted(.currency(code: "USD").precision(.fractionLength(2)))
  }

  var costAccessibilityLabel: String? {
    guard let event, let cost = event.cost else { return nil }
    return cost == 0
      ? String(localized: "Free event")
      : String(localized: "Cost: \(cost.formatted(.currency(code: "USD").precision(.fractionLength(2))))")
  }

  // MARK: - Init

  init(
    eventsService: (any EventsManaging)? = nil,
    stepsService: (any EventStepsManaging)? = nil,
    familyManager: FamilyManager? = nil,
    authManager: (any AuthManaging)? = nil,
    eventId: String
  ) {
    self.eventsService = eventsService ?? EventsServiceImpl()
    self.familyManager = familyManager ?? .shared
    self.authManager = authManager ?? AuthManager.shared
    self.eventId = eventId
    self.steps = EventStepsViewModel(
      service: stepsService ?? EventStepsServiceImpl(), familyManager: familyManager ?? .shared, writeGate: writeGate)
  }

  // MARK: - Loading Helper

  /// Invalidates EventsListViewModel's cached list (Phase 3.6) so an edit,
  /// attended-status change, or delete shows correctly on next visit to the
  /// list screen instead of waiting out the TTL. Call after any mutation.
  private func invalidateEventsListCache() async {
    guard let userId else { return }
    await InMemoryCache.shared.remove(forKey: ListCacheKeys.events(userId: userId))
  }

  // MARK: - Load

  func loadAll() async {
    logger.debug("Loading event: \(self.eventId)")
    isLoading = true
    errorMessage = nil
    isNotFound = false
    defer { isLoading = false }

    guard let userId else {
      self.errorMessage = String(localized: "You must be signed in to view this event.")
      return
    }

    do {
      event = try await eventsService.fetchEvent(id: eventId, userId: userId)
      logger.info("Loaded event: \(self.eventId)")

      await loadRelatedData()
    } catch is CancellationError {
      logger.debug("Load event cancelled")
    } catch let error as URLError where error.code == .cancelled {
      logger.debug("Load event cancelled (request cancelled)")
    } catch {
      logger.error("Failed to load event: \(error.localizedDescription)")
      if Self.isEventNotFound(error) {
        event = nil
        isNotFound = true
        self.errorMessage = nil
      } else {
        self.errorMessage = String(localized: "Failed to load event. Please try again.")
      }
    }
  }

  private static func isEventNotFound(_ error: Error) -> Bool {
    let ns = error as NSError
    if ns.code == 404 { return true }
    let msg = error.localizedDescription.lowercased()
    return msg.contains("not found") || msg.contains("404") || msg.contains("pgrst116")
  }

  private func loadRelatedData() async {
    guard let userId, let event else { return }

    async let coachesTask: () = loadCoaches()
    async let meetingsTask: () = loadMeetings()
    async let metricsTask: () = loadMetrics(userId: userId)
    async let sportTask: () = loadSport(userId: userId)
    async let stepsTask: () = steps.load(event)

    _ = await (coachesTask, meetingsTask, metricsTask, sportTask, stepsTask)
  }

  private func loadSport(userId: String) async {
    defer { hasLookedUpSport = true }
    do {
      sport = try await eventsService.fetchSport(userId: userId)
    } catch {
      // "Other" is still on offer, so a result can be logged without it.
      logger.error("Failed to load the athlete's sport: \(error.localizedDescription)")
    }
  }

  private func loadMetrics(userId: String) async {
    do {
      metrics = try await eventsService.fetchMetrics(eventId: eventId, userId: userId)
      logger.info("Loaded \(self.metrics.count) metrics")
    } catch {
      // intentionally silent: secondary section on an already-loaded event;
      // an empty metrics list here just means nothing to show, not an error.
      logger.error("Failed to load metrics: \(error.localizedDescription)")
    }
  }

  /// Surfaces a failed event write; on a read-only plan a permission failure explains the subscription instead.
  func reportWriteFailure(_ error: Error, fallback: String) async {
    let message = await writeGate.explanation(for: error) ?? fallback
    ViewModelHelpers.handleError(error, userMessage: message, logger: logger) { self.errorMessage = $0 }
  }

  // MARK: - Mark as Attended

  func markAsAttended() async {
    guard event?.attended != true else { return }
    guard await !writeGate.blocksWrite() else { return }
    await ViewModelHelpers.withLoading(set: { self.isSaving = $0 }) {
      do {
        let request = EventUpdateRequest(attended: true)
        let updated = try await eventsService.updateEvent(id: eventId, request: request)
        event = updated
        hapticSuccessTrigger += 1
        showSuccess(String(localized: "Marked as attended"))
        if canLogInteraction { openQuickLog() }
        logger.info("Event marked as attended: \(self.eventId)")
        await invalidateEventsListCache()
      } catch {
        await reportWriteFailure(error, fallback: String(localized: "Failed to update event. Please try again."))
        hapticErrorTrigger += 1
      }
    }
  }

  // MARK: - Edit Event

  func openEditForm() {
    guard let event else { return }
    guard !writeGate.blocksWrite() else { return }
    editData = EditEventData.from(event)
    showEditSheet = true
  }

  func updateEvent() async {
    await ViewModelHelpers.withLoading(set: { self.isSaving = $0 }) {
      do {
        let request = editData.toUpdateRequest()
        let updated = try await eventsService.updateEvent(id: eventId, request: request)
        event = updated
        showEditSheet = false
        hapticSuccessTrigger += 1
        showSuccess(String(localized: "Event updated"))
        logger.info("Event updated: \(self.eventId)")
        await invalidateEventsListCache()
        // A game changed to a camp has steps it never loaded.
        await steps.load(updated)
      } catch {
        await reportWriteFailure(error, fallback: String(localized: "Failed to update event. Please try again."))
        hapticErrorTrigger += 1
      }
    }
  }

  // MARK: - Delete Event

  func confirmDelete() {
    guard !writeGate.blocksWrite() else { return }
    hapticWarningTrigger += 1
    showDeleteConfirmation = true
  }

  func deleteEvent() async {
    guard await !writeGate.blocksWrite() else { return }
    await ViewModelHelpers.withLoading(set: { self.isDeleting = $0 }) {
      do {
        try await eventsService.deleteEvent(id: eventId)
        hapticSuccessTrigger += 1
        shouldDismiss = true
        logger.info("Event deleted: \(self.eventId)")
        await invalidateEventsListCache()
      } catch {
        await reportWriteFailure(error, fallback: String(localized: "Failed to delete event. Please try again."))
        hapticErrorTrigger += 1
      }
    }
  }

  // MARK: - Metrics

  /// The most results the event page shows. Performance has them all.
  private static let resultsShown = 4

  var shownMetrics: [PerformanceMetric] {
    Array(metrics.sorted { $0.createdAt > $1.createdAt }.prefix(Self.resultsShown))
  }

  func startAddMetric() {
    guard !writeGate.blocksWrite() else { return }
    newMetricData = NewMetricData(source: event?.name ?? "")
    metricProblem = nil
    showMetricForm = true
  }

  func clearMetricForm() {
    newMetricData = NewMetricData()
    metricProblem = nil
    showMetricForm = false
  }

  func addMetric() async {
    guard let userId else { return }
    metricProblem = nil
    let unit = newMetricData.savedUnit
    guard let entry = MetricEntry(newMetricData.valueText, type: newMetricData.metricType, unit: unit) else {
      metricProblem = newMetricData.isTime
        ? String(localized: "Enter a time like 1:52.4 or 52.41.")
        : String(localized: "Enter a number like 92.1.")
      return
    }
    guard await !writeGate.blocksWrite() else { return }
    guard let familyUnitId else {
      errorMessage = FamilyUnitID.MissingError.missing.errorDescription
      return
    }
    await ViewModelHelpers.withLoading(set: { self.isSavingMetric = $0 }) {
      do {
        let request = CreateMetricRequest(
          userId: userId,
          familyUnitId: familyUnitId,
          metricType: newMetricData.metricType.rawValue,
          value: entry.value,
          displayValue: entry.displayText(unit: unit),
          unit: unit,
          recordedDate: event?.startDate ?? DateFormatting.dateOnlyString(from: .now),
          eventId: eventId,
          verified: false,
          notes: newMetricData.notes.isEmpty ? nil : newMetricData.notes,
          source: MetricSource.normalized(newMetricData.source)
        )
        let metric = try await eventsService.createMetric(request)
        metrics.append(metric)
        showMetricForm = false
        newMetricData = NewMetricData()
        hapticSuccessTrigger += 1
        showSuccess(String(localized: "Metric recorded"))
        logger.info("Metric created: \(metric.id)")

        // Invalidate PerformanceDashboardViewModel's cached list (Phase 3.6).
        await InMemoryCache.shared.remove(forKey: ListCacheKeys.metrics(userId: userId))
      } catch {
        await reportWriteFailure(error, fallback: String(localized: "Failed to save metric. Please try again."))
        hapticErrorTrigger += 1
      }
    }
  }

  func deleteMetric(id metricId: String) async {
    guard await !writeGate.blocksWrite() else { return }
    do {
      try await eventsService.deleteMetric(id: metricId)
      metrics.removeAll { $0.id == metricId }
      hapticSuccessTrigger += 1
      showSuccess(String(localized: "Metric deleted"))
      logger.info("Metric deleted: \(metricId)")
    } catch {
      logger.error("Failed to delete metric: \(error.localizedDescription)")
      self.errorMessage = await writeGate.explanation(for: error) ?? String(localized: "Failed to delete metric. Please try again.")
      hapticErrorTrigger += 1
    }
  }

  // MARK: - Export Metrics

  func prepareCSVExport() {
    guard let event, !metrics.isEmpty else { return }
    do {
      exportFileURL = try exportService.prepareCSV(metrics: metrics, eventName: event.name)
    } catch {
      logger.error("Failed to write CSV: \(error.localizedDescription)")
      self.errorMessage = String(localized: "Failed to prepare export.")
    }
  }

  func clearExport() {
    if let url = exportFileURL {
      exportService.cleanup(url: url)
    }
    exportFileURL = nil
  }

  func cleanupExport(url: URL) {
    exportService.cleanup(url: url)
  }

  // MARK: - Directions

  func getDirectionsURL() -> URL? {
    guard let event else { return nil }
    var parts: [String] = []
    if let address = event.address, !address.isEmpty { parts.append(address) }
    if let city = event.city, !city.isEmpty { parts.append(city) }
    if let state = event.state, !state.isEmpty { parts.append(state) }

    let query = parts.joined(separator: ", ")
    guard !query.isEmpty,
          let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
      return nil
    }
    return URL(string: "maps://?q=\(encoded)")
  }

  // MARK: - Private Helpers

  func showSuccess(_ message: String) {
    successMessage = message
    showSuccessToast = true
  }

}
