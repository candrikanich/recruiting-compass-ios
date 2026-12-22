import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "EventsListViewModel"
)

@Observable
@MainActor
final class EventsListViewModel {

  nonisolated deinit {}

  // MARK: - State

  var events: [FullEvent] = []
  var isLoading = false
  /// The last load failed. Separate from `errorMessage`, which a failed delete sets too.
  private(set) var loadFailed = false
  var errorMessage: String?
  /// Whose events `events` holds, so switching athlete never shows one athlete's events as another's.
  private var loadedUserId: String?

  /// Drives the error alert directly, without a view-local Binding(get:set:) wrapper.
  var isShowingErrorAlert: Bool {
    get { errorMessage != nil }
    set { if !newValue { errorMessage = nil } }
  }
  // MARK: - Dependencies

  private let eventsService: any EventsManaging
  private let familyManager: FamilyManager
  private let authManager: any AuthManaging

  /// The user whose events we read/write. When a parent is viewing an athlete,
  /// events belong to the athlete (mirrors web + OffersListViewModel); otherwise
  /// the logged-in user's own id.
  var targetUserId: String? {
    familyManager.selectedAthlete?.userId ?? authManager.user?.id
  }

  /// Family unit that owns the schools list. Matches the canonical Schools
  /// feature (and web), which scope the `schools` table by `family_unit_id`.
  var familyUnitId: String? {
    familyManager.familyUnitId
  }

  // MARK: - Init

  let writeGate = WriteGate()

  private let cache: (any CacheManaging)?

  /// TTL for cached events list (seconds).
  private static let eventsListCacheTTL: TimeInterval = 60

  init(
    eventsService: (any EventsManaging)? = nil,
    familyManager: FamilyManager? = nil,
    authManager: (any AuthManaging)? = nil,
    cache: (any CacheManaging)? = nil
  ) {
    self.eventsService = eventsService ?? EventsServiceImpl()
    self.familyManager = familyManager ?? .shared
    self.authManager = authManager ?? AuthManager.shared
    self.cache = cache
  }

  /// False, with the subscription notice showing, when a read-only plan means a new event cannot be saved.
  func canStartCreateEvent() -> Bool {
    !writeGate.blocksWrite()
  }

  /// Invalidates the cached events list so the next `loadEvents()` refetches.
  /// Call after any mutation (delete). `EventDetailViewModel` and
  /// `CreateEventViewModel` invalidate the same key (via `ListCacheKeys.events`)
  /// after edit/attended-toggle/create/delete.
  private func invalidateEventsListCache() async {
    guard let userId = targetUserId else { return }
    await (cache ?? InMemoryCache.shared).remove(forKey: ListCacheKeys.events(userId: userId))
  }

  // MARK: - Load

  func loadEvents() async {
    guard let userId = targetUserId else {
      logger.warning("No userId available for events list")
      return
    }

    logger.debug("Loading events for user: \(userId)")
    if loadedUserId != userId { events = [] }
    loadedUserId = userId
    isLoading = true
    errorMessage = nil
    loadFailed = false
    defer { if loadedUserId == userId { isLoading = false } }

    let cacheKey = ListCacheKeys.events(userId: userId)
    let cacheToUse = cache ?? InMemoryCache.shared

    do {
      let result = try await cacheToUse.getOrFetch(
        [FullEvent].self,
        forKey: cacheKey,
        ttlSeconds: Self.eventsListCacheTTL
      ) {
        try await eventsService.fetchEvents(userId: userId)
      }
      guard loadedUserId == userId else { return }
      events = result.value
      if result.cacheHit {
        logger.info("Loaded \(self.events.count) events from cache")
      } else {
        logger.info("Loaded \(self.events.count) events")
      }
    } catch is CancellationError {
      logger.debug("Load events cancelled (view disappeared)")
    } catch let error as URLError where error.code == .cancelled {
      logger.debug("Load events cancelled (request cancelled)")
    } catch where (error as NSError).domain == NSURLErrorDomain && (error as NSError).code == NSURLErrorCancelled {
      logger.debug("Load events cancelled (URL cancelled)")
    } catch {
      guard loadedUserId == userId else { return }
      logger.error("Failed to load events: \(error.localizedDescription)")
      loadFailed = true
      self.errorMessage = String(localized: "Failed to load events. Please try again.")
    }
  }

  /// False, with the subscription notice showing, when a read-only plan means an event cannot be deleted. A refused
  /// delete removes no rows and returns no error, so without this the row would vanish and reappear on refresh.
  func canStartDeleteEvent() -> Bool {
    !writeGate.blocksWrite()
  }

  func deleteEvent(id: String) async {
    guard !writeGate.blocksWrite() else { return }
    do {
      try await eventsService.deleteEvent(id: id)
      events.removeAll { $0.id == id }
      await invalidateEventsListCache()
    } catch {
      logger.error("Failed to delete event \(id): \(error.localizedDescription)")
      self.errorMessage = String(localized: "Failed to delete event. Please try again.")
    }
  }
}
