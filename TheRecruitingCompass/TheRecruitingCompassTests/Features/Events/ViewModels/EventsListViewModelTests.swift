import XCTest
@testable import TheRecruitingCompass

@MainActor
final class EventsListViewModelTests: XCTestCase {
  nonisolated deinit {}

  private var sut: EventsListViewModel!
  private var mockService: MockEventsService!
  private var mockAuth: MockAuthManager!
  private var mockCache: InMemoryCache!

  override func setUp() {
    super.setUp()
    mockService = MockEventsService()
    mockAuth = MockAuthManager()
    // Fresh instance per test — InMemoryCache.shared would leak state across tests.
    mockCache = InMemoryCache()
    sut = EventsListViewModel(eventsService: mockService, authManager: mockAuth, cache: mockCache)
  }

  override func tearDown() {
    sut = nil
    mockService = nil
    mockAuth = nil
    mockCache = nil
    super.tearDown()
  }

  // MARK: - Initial State

  func testInitialState_isEmpty() {
    XCTAssertTrue(sut.events.isEmpty)
    XCTAssertFalse(sut.isLoading)
    XCTAssertNil(sut.errorMessage)
    XCTAssertFalse(sut.loadFailed)
  }

  // MARK: - Load Events

  func testLoadEvents_onSuccess_populatesEvents() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.stubbedEvents = [
      .mock(id: "e1", name: "Spring Showcase"),
      .mock(id: "e2", name: "Summer Camp")
    ]

    await sut.loadEvents()

    XCTAssertEqual(sut.events.count, 2)
    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(mockService.fetchEventsCallCount, 1)
    XCTAssertEqual(mockService.lastFetchEventsUserId, "user-1")
  }

  func testLoadEvents_onFailure_setsError() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.shouldThrowFetchEvents = true

    await sut.loadEvents()

    XCTAssertTrue(sut.events.isEmpty)
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertTrue(sut.loadFailed)
  }

  func testLoadEvents_noUser_skipsLoad() async {
    mockAuth.user = nil

    await sut.loadEvents()

    XCTAssertEqual(mockService.fetchEventsCallCount, 0)
  }

  func testLoadEvents_clearsErrorBeforeLoad() async {
    mockAuth.user = userMock(id: "user-1")
    sut.errorMessage = "Previous error"

    await sut.loadEvents()

    XCTAssertNil(sut.errorMessage)
  }

  func testLoadEvents_clearsLoadingAfterCompletion() async {
    mockAuth.user = userMock(id: "user-1")

    await sut.loadEvents()

    XCTAssertFalse(sut.isLoading)
  }

  // MARK: - List Fetch Caching Tests (Phase 3.6)

  func testLoadEvents_SecondLoad_UsesCacheAndSkipsService() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.stubbedEvents = [.mock(id: "e1", name: "Spring Showcase")]

    await sut.loadEvents()
    XCTAssertEqual(mockService.fetchEventsCallCount, 1)

    mockService.stubbedEvents = [.mock(id: "e2", name: "Summer Camp")]
    await sut.loadEvents()

    XCTAssertEqual(mockService.fetchEventsCallCount, 1)
    XCTAssertEqual(sut.events.first?.id, "e1")
  }

  func testDeleteEvent_InvalidatesListCache_NextLoadRefetches() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.stubbedEvents = [.mock(id: "e1", name: "Event")]
    await sut.loadEvents()
    XCTAssertEqual(mockService.fetchEventsCallCount, 1)

    await sut.deleteEvent(id: "e1")

    mockService.stubbedEvents = []
    await sut.loadEvents()

    XCTAssertEqual(mockService.fetchEventsCallCount, 2)
  }

  func testEventDetailOrCreateViewModel_Mutation_InvalidatesEventsListCache() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.stubbedEvents = [.mock(id: "e1", name: "Event")]
    await sut.loadEvents()
    XCTAssertEqual(mockService.fetchEventsCallCount, 1)

    // Simulate what EventDetailViewModel/CreateEventViewModel do on
    // edit/attended-toggle/create/delete: invalidate the same cache key via
    // the shared ListCacheKeys builder.
    await mockCache.remove(forKey: ListCacheKeys.events(userId: "user-1"))

    mockService.stubbedEvents = [.mock(id: "e1", name: "Event"), .mock(id: "e2", name: "New Event")]
    await sut.loadEvents()

    XCTAssertEqual(mockService.fetchEventsCallCount, 2)
    XCTAssertEqual(sut.events.count, 2)
  }

  // MARK: - Delete

  func testDeleteEvent_removesEventFromList() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.stubbedEvents = [
      .mock(id: "e1", name: "Keep"),
      .mock(id: "e2", name: "Delete Me")
    ]
    await sut.loadEvents()

    await sut.deleteEvent(id: "e2")

    XCTAssertEqual(sut.events.count, 1)
    XCTAssertEqual(sut.events.first?.name, "Keep")
    XCTAssertEqual(mockService.deleteEventCallCount, 1)
    XCTAssertEqual(mockService.lastDeleteEventId, "e2")
  }

  func testDeleteEvent_onFailure_setsError() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.stubbedEvents = [.mock(id: "e1", name: "Event")]
    await sut.loadEvents()
    mockService.shouldThrowDeleteEvent = true

    await sut.deleteEvent(id: "e1")

    XCTAssertEqual(sut.events.count, 1) // not removed on failure
    XCTAssertNotNil(sut.errorMessage)
  }

  func testDeleteEvent_callsServiceWithCorrectId() async {
    mockAuth.user = userMock(id: "user-1")
    mockService.stubbedEvents = [.mock(id: "abc-123", name: "Event")]
    await sut.loadEvents()

    await sut.deleteEvent(id: "abc-123")

    XCTAssertEqual(mockService.lastDeleteEventId, "abc-123")
  }

  // MARK: - Athlete Targeting

  func testLoadEvents_parentViewingAthlete_usesAthleteUserId() async {
    let familyManager = ParentViewingAthleteFixture.makeFamilyManager(authManager: mockAuth)
    sut = EventsListViewModel(
      eventsService: mockService,
      familyManager: familyManager,
      authManager: mockAuth
    )

    await sut.loadEvents()

    XCTAssertEqual(mockService.lastFetchEventsUserId, ParentViewingAthleteFixture.athleteUserId)
  }

  // MARK: - Helpers

  private func userMock(id: String) -> User {
    User(
      id: id,
      email: "test@example.com",
      emailConfirmedAt: nil,
      createdAt: "2026-02-17T00:00:00Z",
      updatedAt: "2026-02-17T00:00:00Z",
      role: .player
    )
  }
}
