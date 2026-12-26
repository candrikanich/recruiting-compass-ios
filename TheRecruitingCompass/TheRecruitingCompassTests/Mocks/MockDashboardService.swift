import Foundation
@testable import TheRecruitingCompass

final class MockDashboardService: DashboardManaging, @unchecked Sendable {
  // MARK: - Call Counts

  var fetchStatsCallCount = 0
  var fetchSchoolsCallCount = 0
  var fetchCoachesCallCount = 0
  var fetchInteractionsCallCount = 0
  var fetchInteractionsSinceCallCount = 0
  var fetchLatestInteractionCallCount = 0
  var fetchOffersCallCount = 0
  var fetchEventsCallCount = 0
  var fetchMetricsCallCount = 0
  var fetchSuggestionsCallCount = 0
  var dismissSuggestionCallCount = 0
  var completeSuggestionCallCount = 0

  // MARK: - Captured Arguments

  var lastFetchStatsFamilyUnitId: String?
  var lastFetchStatsUserId: String?
  var lastFetchInteractionsSinceFamilyUnitId: String?
  var lastFetchLatestInteractionFamilyUnitId: String?
  var lastFetchEventsStartingOnOrAfter: String?
  var lastFetchEventsLimit: Int?
  var lastDismissedSuggestionId: String?
  var lastCompletedSuggestionId: String?

  // MARK: - Error Flags

  var shouldThrowFetchStats = false
  /// Thrown by fetchStats when set (takes precedence over shouldThrowFetchStats).
  var fetchStatsError: Error?
  var shouldThrowFetchSuggestions = false
  var shouldThrowFetchEvents = false
  var shouldThrowFetchMetrics = false
  var shouldThrowFetchInteractions = false
  var shouldThrowFetchSchools = false
  var shouldThrowDismissSuggestion = false
  var shouldThrowCompleteSuggestion = false

  // MARK: - Configurable Return Values

  var stubbedStats = DashboardStats(
    coachCount: 5,
    schoolCount: 10,
    interactionCount: 20,
    totalOffers: 3,
    acceptedOffers: 1,
    acceptanceRate: 0.33
  )
  var stubbedSchools: [School] = []
  var stubbedCoaches: [Coach] = []
  var stubbedInteractions: [Interaction] = []
  var stubbedOffers: [Offer] = []
  var stubbedEvents: [FullEvent] = []
  var stubbedMetrics: [PerformanceMetric] = []
  var stubbedSuggestions: [Suggestion] = []
  var stubbedSuggestionsPendingCount: Int = 0

  var lastSuggestionsAthleteId: String?

  var stubbedFirstRunSignals = FirstRunSignals(coachCount: 0, conversationCount: 0, favoriteSchoolName: nil)
  var shouldThrowFetchFirstRunSignals = false
  /// Awaited inside `fetchFirstRunSignals` so tests can hold the counts request in flight.
  var fetchFirstRunSignalsGate: (@Sendable () async -> Void)?
  private(set) var requestedFirstRunSignalFamilyUnitIds: [String] = []

  // MARK: - DashboardManaging

  /// Awaited inside `fetchStats` so a test can hold the stats request in flight.
  var fetchStatsGate: AsyncGate?

  func fetchStats(familyUnitId: String, userId: String) async throws -> DashboardStats {
    fetchStatsCallCount += 1
    await fetchStatsGate?.wait()
    lastFetchStatsFamilyUnitId = familyUnitId
    lastFetchStatsUserId = userId
    if let fetchStatsError { throw fetchStatsError }
    if shouldThrowFetchStats {
      throw NSError(domain: "MockDashboard", code: 1, userInfo: [NSLocalizedDescriptionKey: "Mock fetch stats error"])
    }
    return stubbedStats
  }

  func fetchFirstRunSignals(familyUnitId: String) async throws -> FirstRunSignals {
    requestedFirstRunSignalFamilyUnitIds.append(familyUnitId)
    // What the server held when the request was sent, however long the response takes to come back.
    let snapshot = stubbedFirstRunSignals
    let shouldThrow = shouldThrowFetchFirstRunSignals
    await fetchFirstRunSignalsGate?()
    if shouldThrow {
      throw NSError(domain: "MockDashboard", code: 7, userInfo: [NSLocalizedDescriptionKey: "Mock signals error"])
    }
    return snapshot
  }

  func fetchSchools(familyUnitId: String) async throws -> [School] {
    fetchSchoolsCallCount += 1
    if shouldThrowFetchSchools {
      throw NSError(domain: "MockDashboard", code: 5, userInfo: [NSLocalizedDescriptionKey: "Mock fetch schools error"])
    }
    return stubbedSchools
  }

  func fetchCoaches(schoolIds: [String]) async throws -> [Coach] {
    fetchCoachesCallCount += 1
    return stubbedCoaches
  }

  func fetchInteractions(familyUnitId: String, limit: Int?) async throws -> [Interaction] {
    fetchInteractionsCallCount += 1
    if shouldThrowFetchInteractions {
      throw NSError(domain: "MockDashboard", code: 6, userInfo: [NSLocalizedDescriptionKey: "Mock fetch interactions error"])
    }
    return stubbedInteractions
  }

  func fetchInteractions(familyUnitId: String, since: Date) async throws -> [Interaction] {
    fetchInteractionsSinceCallCount += 1
    lastFetchInteractionsSinceFamilyUnitId = familyUnitId
    if shouldThrowFetchInteractions {
      throw NSError(domain: "MockDashboard", code: 6, userInfo: [NSLocalizedDescriptionKey: "Mock fetch interactions error"])
    }
    return stubbedInteractions.filter { $0.familyUnitId == familyUnitId }
  }

  /// Mirrors the real query: newest `occurredAt` first, rows without one last.
  func fetchLatestInteraction(familyUnitId: String) async throws -> Interaction? {
    fetchLatestInteractionCallCount += 1
    lastFetchLatestInteractionFamilyUnitId = familyUnitId
    if shouldThrowFetchInteractions {
      throw NSError(domain: "MockDashboard", code: 6, userInfo: [NSLocalizedDescriptionKey: "Mock fetch interactions error"])
    }
    return stubbedInteractions
      .filter { $0.familyUnitId == familyUnitId }
      .max { ($0.occurredAt ?? "") < ($1.occurredAt ?? "") }
  }

  func fetchOffers(userId: String) async throws -> [Offer] {
    fetchOffersCallCount += 1
    return stubbedOffers
  }

  func fetchEvents(userId: String, startingOnOrAfter: String?, limit: Int?) async throws -> [FullEvent] {
    fetchEventsCallCount += 1
    lastFetchEventsStartingOnOrAfter = startingOnOrAfter
    lastFetchEventsLimit = limit
    if shouldThrowFetchEvents {
      throw NSError(domain: "MockDashboard", code: 3, userInfo: [NSLocalizedDescriptionKey: "Mock fetch events error"])
    }
    return stubbedEvents
  }

  func fetchMetrics(userId: String, limit: Int?) async throws -> [PerformanceMetric] {
    fetchMetricsCallCount += 1
    if shouldThrowFetchMetrics {
      throw NSError(domain: "MockDashboard", code: 4, userInfo: [NSLocalizedDescriptionKey: "Mock fetch metrics error"])
    }
    return stubbedMetrics
  }

  /// When set, the list fetch waits here until opened (holds a screen in its loading state).
  var fetchGate: AsyncGate?

  func fetchSuggestions(location: String, athleteId: String?, accessToken: String?) async throws -> (suggestions: [Suggestion], pendingCount: Int) {
    await fetchGate?.wait()
    fetchSuggestionsCallCount += 1
    lastSuggestionsAthleteId = athleteId
    if shouldThrowFetchSuggestions {
      throw NSError(domain: "MockDashboard", code: 2, userInfo: [NSLocalizedDescriptionKey: "Mock fetch suggestions error"])
    }
    return (stubbedSuggestions, stubbedSuggestionsPendingCount)
  }

  private(set) var releaseQueuedCallCount = 0
  private(set) var lastReleaseAthleteId: String?
  var shouldThrowReleaseQueued = false
  /// Awaited inside `releaseQueuedSuggestions` so a test can tap twice while the first is in flight.
  var releaseGate: AsyncGate?

  func releaseQueuedSuggestions(athleteId: String?, accessToken: String?) async throws {
    releaseQueuedCallCount += 1
    lastReleaseAthleteId = athleteId
    await releaseGate?.wait()
    if shouldThrowReleaseQueued {
      throw NSError(domain: "MockDashboard", code: 9, userInfo: [NSLocalizedDescriptionKey: "Mock release error"])
    }
  }

  func dismissSuggestion(id: String, accessToken: String?) async throws {
    dismissSuggestionCallCount += 1
    lastDismissedSuggestionId = id
    if shouldThrowDismissSuggestion {
      throw NSError(domain: "MockDashboard", code: 7, userInfo: [NSLocalizedDescriptionKey: "Mock dismiss suggestion error"])
    }
  }

  func completeSuggestion(id: String, accessToken: String?) async throws {
    completeSuggestionCallCount += 1
    lastCompletedSuggestionId = id
    if shouldThrowCompleteSuggestion {
      throw NSError(domain: "MockDashboard", code: 8, userInfo: [NSLocalizedDescriptionKey: "Mock complete suggestion error"])
    }
  }
}
