import CoreLocation
import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SchoolsListViewModel")

/// Result of a best-effort export-time fetch: `succeeded` distinguishes a confirmed-empty
/// result from a swallowed fetch failure that also produced an empty array.
private struct ExportFetchResult<T> {
  let items: [T]
  let succeeded: Bool
}

@Observable
@MainActor
final class SchoolsListViewModel {

  nonisolated deinit {}
  var allSchools: [School] = [] {
    didSet {
      recomputeFilteredSchools()
      recomputeAnalytics()
    }
  }
  var isLoading = false
  var errorMessage: String?
  var filters = SchoolFilters() {
    didSet { recomputeFilteredSchools() }
  }
  let writeGate = WriteGate()
  var showDeleteConfirmation = false
  var schoolToDelete: School?
  var isDeleting = false
  var deleteErrorMessage: String?

  /// Drives the delete-error alert directly, without a view-local Binding(get:set:) wrapper.
  var isShowingDeleteError: Bool {
    get { deleteErrorMessage != nil }
    set { if !newValue { deleteErrorMessage = nil } }
  }
  var successMessage: String?
  var showSuccessToast = false
  var exportFileURL: URL?

  /// Home location for distance filter and sort, from Settings (user_preferences).
  var homeLocation: CLLocationCoordinate2D? {
    get { homeLocationFromPreferences }
    set {
      homeLocationFromPreferences = newValue
      recomputeFilteredSchools()
    }
  }

  /// Cached home location from user_preferences (Settings → Home location). Loaded in loadSchools().
  private var homeLocationFromPreferences: CLLocationCoordinate2D?

  /// Cached athlete profile for Personal Fit signals. Loaded in loadSchools().
  private var athleteProfile: PlayerDetails?

  func overallFit(for school: School) -> OverallPersonalFit? {
    PersonalFitCalculator.overall(PersonalFitCalculator.calculate(athlete: athleteProfile, school: school))
  }

  let schoolsService: any SchoolsManaging
  private let familyManager: FamilyManager
  private let preferenceService: any PreferenceManaging
  private let authManager: any AuthManaging
  private let interactionsService: any InteractionsManaging
  private let eventsService: any EventsManaging
  private let coachesService: any CoachesManaging
  private let offersService: any OffersManaging
  private let filterAndSort = FilterAndSortSchoolsUseCase()
  private let computeAnalytics = ComputeSchoolAnalyticsUseCase()
  private let deleteSchoolUseCase: DeleteSchoolUseCase

  /// School IDs with a real logged visit — a visit-type interaction or a past-dated
  /// visit event. Drives the "Visited" stat (see `analytics`); populated in `loadSchools()`.
  /// Status is deliberately NOT a visit signal (invited/scheduled ≠ visited).
  private(set) var visitedSchoolIds: Set<String> = []

  /// School IDs with ≥1 logged interaction of any type. Drives the "Contacted"
  /// stat (activity-derived, matching the dashboard's interaction count — NOT the
  /// `status` field). Populated alongside `visitedSchoolIds` in `loadSchools()`.
  private(set) var contactedSchoolIds: Set<String> = []
  private var distanceCache: [String: Double] = [:]
  private var distanceCacheOrderedKeys: [String] = []
  private static let maxDistanceCacheEntries = 300

  /// Cached derived list — recomputed via `recomputeFilteredSchools()` whenever
  /// `allSchools`, `filters`, or `homeLocation` change (see their didSet/setter hooks).
  /// Do not compute this inline elsewhere; it would go stale silently.
  private(set) var filteredSchools: [School] = []

  /// Full-list stats. One pass over `allSchools`, not on every filter keystroke.
  private(set) var analytics = SchoolAnalytics(
    totalCount: 0,
    favoritesCount: 0,
    visitedCount: 0,
    contactedCount: 0
  )

  private func recomputeFilteredSchools() {
    filteredSchools = filterAndSort.execute(
      schools: allSchools,
      filters: filters,
      homeLocation: homeLocation,
      overallFit: { overallFit(for: $0) },
      distance: { cachedDistance(for: $0, from: $1) }
    )
  }

  var availableStates: [String] {
    let states = allSchools.compactMap { $0.state }
    return Array(Set(states)).sorted()
  }

  var resultCount: Int {
    filteredSchools.count
  }

  var activeFilterCount: Int {
    filters.activeFilterCount
  }

  var showWarningBanner: Bool {
    allSchools.count >= 30
  }

  private func recomputeAnalytics() {
    let next = computeAnalytics.execute(
      schools: allSchools,
      visitedSchoolIds: visitedSchoolIds,
      contactedSchoolIds: contactedSchoolIds
    )
    guard analytics != next else { return }
    analytics = next
  }

  private let cache: (any CacheManaging)?

  /// TTL for cached school list (seconds). Short — schools change relatively
  /// often (status updates, new adds) and this only smooths back-navigation.
  private static let schoolsListCacheTTL: TimeInterval = 60

  init(
    schoolsService: (any SchoolsManaging)? = nil,
    familyManager: FamilyManager? = nil,
    preferenceService: (any PreferenceManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    interactionsService: (any InteractionsManaging)? = nil,
    eventsService: (any EventsManaging)? = nil,
    coachesService: (any CoachesManaging)? = nil,
    offersService: (any OffersManaging)? = nil,
    cache: (any CacheManaging)? = nil,
    deleteSchool: DeleteSchoolUseCase? = nil
  ) {
    let repository: any SchoolsManaging = schoolsService ?? SchoolsServiceImpl(supabaseManager: .shared)
    self.schoolsService = repository
    self.familyManager = familyManager ?? .shared
    self.preferenceService = preferenceService ?? PreferenceServiceImpl(supabaseManager: .shared)
    self.authManager = authManager ?? AuthManager.shared
    self.interactionsService = interactionsService ?? InteractionsServiceImpl(supabaseManager: .shared)
    self.eventsService = eventsService ?? EventsServiceImpl(supabaseManager: .shared)
    self.coachesService = coachesService ?? CoachesServiceImpl(supabaseManager: .shared)
    self.offersService = offersService ?? OffersServiceImpl(supabaseManager: .shared)
    self.cache = cache
    self.deleteSchoolUseCase = deleteSchool ?? DeleteSchoolUseCase(repository: repository)
  }

  /// Invalidates the cached school list so the next `loadSchools()` refetches.
  /// Call after any mutation (delete, favorite toggle) so a cached stale list
  /// isn't served on next screen appearance. `AddSchoolViewModel` invalidates
  /// the same key (via `ListCacheKeys.schools`) after creating a school.
  private func invalidateSchoolsListCache() async {
    guard let familyUnitId = familyManager.currentMember?.familyUnitId else { return }
    await (cache ?? InMemoryCache.shared).remove(forKey: ListCacheKeys.schools(familyUnitId: familyUnitId))
  }

  func loadSchools() async {
    guard let familyUnitId = familyManager.currentMember?.familyUnitId else {
      logger.warning("No familyUnitId available")
      errorMessage = String(localized: "Unable to load schools. Please try again.")
      return
    }

    isLoading = true
    errorMessage = nil
    distanceCache.removeAll()
    distanceCacheOrderedKeys.removeAll()
    defer { isLoading = false }

    let cacheKey = ListCacheKeys.schools(familyUnitId: familyUnitId)
    let cacheToUse = cache ?? InMemoryCache.shared

    do {
      let result = try await cacheToUse.getOrFetch(
        [School].self,
        forKey: cacheKey,
        ttlSeconds: Self.schoolsListCacheTTL
      ) {
        try await schoolsService.fetchSchools(familyUnitId: familyUnitId)
      }
      allSchools = result.value
      if result.cacheHit {
        logger.info("Loaded \(self.allSchools.count) schools from cache")
      } else {
        logger.info("Loaded \(self.allSchools.count) schools")
      }

      await refreshInteractionDerivedIds(familyUnitId: familyUnitId)

      // Load home location from Settings (user_preferences).
      do {
        if let location: HomeLocation = try await preferenceService.fetchPreferences(category: .location, userId: familyManager.selectedAthlete?.userId),
           let lat = location.latitude, let lon = location.longitude {
          homeLocationFromPreferences = CLLocationCoordinate2D(latitude: lat, longitude: lon)
          logger.debug("Using home location from preferences")
        } else {
          homeLocationFromPreferences = nil
        }
      } catch {
        // intentionally silent: distance-based sort just falls back to
        // having no reference point (schools sort as if distance is
        // unknown) rather than blocking the schools list on a preferences
        // fetch failure.
        logger.debug("Could not load home location from preferences: \(error.localizedDescription)")
        homeLocationFromPreferences = nil
      }

      // Load athlete profile for Personal Fit signals.
      athleteProfile = try? await preferenceService.fetchPreferences(
        category: .player, userId: familyManager.selectedAthlete?.userId)
      recomputeFilteredSchools()
    } catch {
      logger.error("Failed to load schools: \(error.localizedDescription)")
      errorMessage = String(localized: "Failed to load schools. Please try again.")
    }
  }

  /// Recomputes `visitedSchoolIds` and `contactedSchoolIds` from interaction/event
  /// signals. Fetches run independently so a failure in one (or a missing athlete for
  /// events) never blocks the schools list; we union what succeeds.
  ///
  /// - `contactedSchoolIds`: any interaction of any type (activity = contact made).
  /// - `visitedSchoolIds`: a visit-type interaction OR a past-dated visit event.
  ///   Status is deliberately NOT a visit signal (invited/scheduled ≠ visited).
  private func refreshInteractionDerivedIds(familyUnitId: String) async {
    async let contactSignals = fetchContactSignals(familyUnitId: familyUnitId)
    async let visitEvents = fetchVisitEvents(userId: familyManager.selectedAthlete?.userId)

    var visited: Set<String> = []
    var contacted: Set<String> = []
    for signal in await contactSignals {
      guard let schoolId = signal.schoolId else { continue }
      contacted.insert(schoolId)
      if signal.type == .inPersonVisit { visited.insert(schoolId) }
    }
    let now = Date()
    for event in await visitEvents {
      guard let schoolId = event.schoolId,
        let start = Self.parseDate(event.startDate), start <= now
      else { continue }
      visited.insert(schoolId)
    }
    visitedSchoolIds = visited
    contactedSchoolIds = contacted
    recomputeAnalytics()
  }

  private func fetchContactSignals(familyUnitId: String) async -> [SchoolContactSignal] {
    do {
      return try await interactionsService.fetchSchoolContactSignals(familyUnitId: familyUnitId)
    } catch {
      logger.debug("Could not load interactions for visit signal: \(error.localizedDescription)")
      return []
    }
  }

  private func fetchVisitEvents(userId: String?) async -> [SchoolVisitEvent] {
    guard let userId else { return [] }
    do {
      return try await eventsService.fetchVisitEvents(userId: userId)
    } catch {
      logger.debug("Could not load events for visit signal: \(error.localizedDescription)")
      return []
    }
  }

  /// Parses an event `start_date`, tolerating ISO8601 (with/without fractional seconds)
  /// and plain `yyyy-MM-dd` date-only values.
  private static func parseDate(_ value: String) -> Date? {
    if let date = Interaction.iso8601Formatter.date(from: value) { return date }
    if let date = Interaction.iso8601FallbackFormatter.date(from: value) { return date }
    return dateOnlyFormatter.date(from: value)
  }

  private static let dateOnlyFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .iso8601)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
  }()

  func confirmDelete(school: School) {
    guard !writeGate.blocksWrite() else { return }
    schoolToDelete = school
    showDeleteConfirmation = true
  }

  func deleteSchool() async {
    guard await !writeGate.blocksWrite() else { return }
    guard let school = schoolToDelete else { return }

    isDeleting = true
    deleteErrorMessage = nil
    defer {
      isDeleting = false
      showDeleteConfirmation = false
    }

    do {
      let outcome = try await deleteSchoolUseCase.execute(id: school.id)
      allSchools.removeAll { $0.id == school.id }
      distanceCache.removeValue(forKey: school.id)
      distanceCacheOrderedKeys.removeAll { $0 == school.id }
      switch outcome {
      case .simple:
        successMessage = String(localized: "School deleted successfully")
        logger.info("School deleted: \(school.name)")
      case .cascade(let result):
        let totalDeleted = result.deletedInteractions + result.deletedNotes
        successMessage = totalDeleted > 0
          ? String(localized: "School and \(totalDeleted) related items deleted")
          : String(localized: "School deleted successfully")
        logger.info("Cascade delete successful: \(school.name)")
      }
      showSuccessToast = true
      await invalidateSchoolsListCache()
    } catch {
      logger.error("Delete failed: \(error.localizedDescription)")
      deleteErrorMessage = await writeGate.explanation(for: error) ?? String(localized: "Failed to delete school. Please try again.")
    }
  }

  /// A tap while that school's save is in flight is ignored: overlapping
  /// saves can land out of order and roll back over the newer tap.
  @ObservationIgnored private var savingFavoriteIds: Set<String> = []

  func toggleFavorite(school: School) async {
    guard await !writeGate.blocksWrite() else { return }
    guard !savingFavoriteIds.contains(school.id) else { return }
    savingFavoriteIds.insert(school.id)
    defer { savingFavoriteIds.remove(school.id) }

    let originalSchool = school
    let newFavoriteState = !school.isFavorite

    if let index = allSchools.firstIndex(where: { $0.id == school.id }) {
      allSchools[index] = school.with(isFavorite: newFavoriteState)
    }

    do {
      try await schoolsService.toggleFavorite(id: school.id, isFavorite: newFavoriteState)
      logger.info("Favorite toggled for school: \(school.name)")
      await invalidateSchoolsListCache()
    } catch {
      logger.error("Failed to toggle favorite: \(error.localizedDescription)")

      if let index = allSchools.firstIndex(where: { $0.id == school.id }) {
        allSchools[index] = originalSchool
      }

      errorMessage = await writeGate.explanation(for: error) ?? String(localized: "Failed to update favorite. Please try again.")
    }
  }

  func clearFilters() {
    filters = SchoolFilters(sortBy: filters.sortBy)
  }

  func cachedDistance(for school: School, from coordinate: CLLocationCoordinate2D) -> Double? {
    if let cached = distanceCache[school.id] {
      return cached
    }

    guard let distance = school.distanceTo(from: coordinate) else {
      return nil
    }

    if distanceCacheOrderedKeys.count >= Self.maxDistanceCacheEntries, let keyToEvict = distanceCacheOrderedKeys.first {
      distanceCache.removeValue(forKey: keyToEvict)
      distanceCacheOrderedKeys.removeFirst()
    }
    distanceCache[school.id] = distance
    distanceCacheOrderedKeys.append(school.id)
    return distance
  }

  private(set) var isExporting = false

  /// Snapshots `filteredSchools`/`familyUnitId` before the two awaits below so a filter change,
  /// family switch, or list refresh mid-suspension can't produce coach/offer/interaction data
  /// scoped to a different set of schools than the rows actually written to the CSV.
  func prepareSchoolExport() async {
    guard !isExporting else { return }
    isExporting = true
    defer { isExporting = false }

    let schools = filteredSchools
    let schoolIds = schools.map(\.id)
    let familyUnitId = familyManager.currentMember?.familyUnitId
    do {
      async let coaches = fetchCoachesForExport(schoolIds: schoolIds)
      async let offers = fetchOffersForExport(familyUnitId: familyUnitId)
      async let interactions = fetchInteractionsForExport(familyUnitId: familyUnitId)
      let (coachResult, offerResult, interactionResult) = await (coaches, offers, interactions)
      exportFileURL = try SchoolExportService().prepareCSV(
        schools: schools,
        coaches: coachResult.items,
        offers: offerResult.items,
        interactions: interactionResult.items
      )
      // The CSV still generates on a partial fetch failure — zero counts / blank offer columns
      // read the same as genuinely-empty data. Surface which ones couldn't be confirmed so the
      // user doesn't mistake "failed to fetch" for "confirmed zero."
      var missing: [String] = []
      if !coachResult.succeeded { missing.append("coach") }
      if !offerResult.succeeded { missing.append("offer") }
      if !interactionResult.succeeded { missing.append("interaction") }
      if !missing.isEmpty {
        errorMessage = "Exported, but \(missing.joined(separator: "/")) data could not be confirmed and may show as empty."
      }
    } catch {
      logger.error("Failed to prepare school export: \(error.localizedDescription)")
      errorMessage = "Failed to export schools. Please try again."
    }
  }

  /// Coach fetch failure degrades to an empty list rather than blocking export — `succeeded`
  /// tells the caller whether that's a confirmed zero or an unconfirmed fetch failure.
  private func fetchCoachesForExport(schoolIds: [String]) async -> ExportFetchResult<Coach> {
    guard !schoolIds.isEmpty else { return ExportFetchResult(items: [], succeeded: true) }
    do {
      return ExportFetchResult(items: try await coachesService.fetchCoaches(schoolIds: schoolIds), succeeded: true)
    } catch {
      logger.debug("Could not load coaches for export: \(error.localizedDescription)")
      return ExportFetchResult(items: [], succeeded: false)
    }
  }

  /// Family-scoped (not `userId`-scoped) so an export includes offers belonging to every
  /// athlete in the family, matching web's family-keyed offers fetch.
  private func fetchOffersForExport(familyUnitId: String?) async -> ExportFetchResult<Offer> {
    guard let familyUnitId else { return ExportFetchResult(items: [], succeeded: true) }
    do {
      return ExportFetchResult(items: try await offersService.fetchOffers(familyUnitId: familyUnitId), succeeded: true)
    } catch {
      logger.debug("Could not load offers for export: \(error.localizedDescription)")
      return ExportFetchResult(items: [], succeeded: false)
    }
  }

  /// Fetched at export time so a family switch, or an interaction logged/deleted since the list
  /// last loaded, is reflected in the export. The list itself loads only contact signals.
  private func fetchInteractionsForExport(familyUnitId: String?) async -> ExportFetchResult<Interaction> {
    guard let familyUnitId else { return ExportFetchResult(items: [], succeeded: true) }
    do {
      return ExportFetchResult(items: try await interactionsService.fetchInteractions(familyUnitId: familyUnitId), succeeded: true)
    } catch {
      logger.debug("Could not load interactions for export: \(error.localizedDescription)")
      return ExportFetchResult(items: [], succeeded: false)
    }
  }

  func cleanupExport(url: URL) {
    guard exportFileURL == url else { return }
    SchoolExportService().cleanup(url: url)
    exportFileURL = nil
  }

}
