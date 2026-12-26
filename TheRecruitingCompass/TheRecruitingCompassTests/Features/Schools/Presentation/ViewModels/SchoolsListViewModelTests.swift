// swiftlint:disable file_length type_body_length
import XCTest
import CoreLocation
@testable import TheRecruitingCompass

@MainActor
final class SchoolsListViewModelTests: XCTestCase {
  nonisolated deinit {}

  private var sut: SchoolsListViewModel!
  private var mockService: MockSchoolsService!
  private var mockAuthManager: MockAuthManager!
  private var mockFamilyManager: FamilyManager!
  private var mockFamilyService: MockFamilyService!
  private var mockInteractionsService: MockInteractionsService!
  private var mockEventsService: MockEventsService!
  private var mockCoachesService: MockCoachesService!
  private var mockOffersService: MockOffersService!
  private var mockCache: InMemoryCache!
  private var mockPreferenceService: MockPreferenceManager!

  override func setUp() async throws {
    mockService = MockSchoolsService()
    mockAuthManager = MockAuthManager()
    mockFamilyService = MockFamilyService()
    mockInteractionsService = MockInteractionsService()
    mockEventsService = MockEventsService()
    mockCoachesService = MockCoachesService()
    mockOffersService = MockOffersService()
    mockPreferenceService = MockPreferenceManager()
    // Fresh instance per test — InMemoryCache.shared would leak state across tests.
    mockCache = InMemoryCache()
    mockFamilyManager = FamilyManager(
      familyService: mockFamilyService,
      authManager: mockAuthManager
    )

    mockAuthManager.setMockUser(User(
      id: "user-1",
      email: "test@test.com",
      emailConfirmedAt: "2024-01-01T00:00:00Z",
      createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z",
      role: nil
    ))

    let athleteMember = FamilyMember(
      id: "member-1",
      userId: "user-1",
      familyUnitId: "family-1",
      role: "athlete",
      addedAt: "2024-01-01T00:00:00Z",
      user: nil
    )
    mockFamilyManager.currentMember = athleteMember
    // Enables `selectedAthlete` so the Visited event fetch (keyed by athlete userId) resolves.
    mockFamilyManager.familyMembers = [athleteMember]
    mockFamilyManager.selectedAthleteId = athleteMember.id

    sut = SchoolsListViewModel(
      schoolsService: mockService,
      familyManager: mockFamilyManager,
      preferenceService: mockPreferenceService,
      authManager: mockAuthManager,
      interactionsService: mockInteractionsService,
      eventsService: mockEventsService,
      coachesService: mockCoachesService,
      offersService: mockOffersService,
      cache: mockCache
    )
  }

  override func tearDown() async throws {
    sut = nil
    mockService = nil
    mockAuthManager = nil
    mockFamilyManager = nil
    mockFamilyService = nil
    mockInteractionsService = nil
    mockEventsService = nil
    mockCoachesService = nil
    mockOffersService = nil
    mockCache = nil
    mockPreferenceService = nil
  }

  // MARK: - Test Helpers

  private func makeSchool(
    id: String = "school-1",
    name: String = "Stanford University",
    location: String? = "Stanford, CA",
    city: String? = "Stanford",
    state: String? = "CA",
    division: String? = "D1",
    conference: String? = "Pac-12",
    isFavorite: Bool = false,
    status: String = "interested",
    notes: String? = nil,
    pros: [String] = [],
    cons: [String] = [],
    latitude: Double? = nil,
    longitude: Double? = nil,
    studentSize: Int? = nil,
    tuitionOOS: Double? = nil
  ) -> School {
    let hasAcademicInfo = latitude != nil || longitude != nil || studentSize != nil || tuitionOOS != nil
    return School(
      id: id,
      userId: "user-1",
      name: name,
      location: location,
      city: city,
      state: state,
      division: division,
      conference: conference,
      ranking: nil,
      isFavorite: isFavorite,
      website: nil,
      faviconUrl: nil,
      twitterHandle: nil,
      instagramHandle: nil,
      ncaaId: nil,
      status: status,
      statusChangedAt: "2026-02-01T10:00:00Z",
      notes: notes,
      pros: pros,
      cons: cons,
      offerDetails: nil,
      academicInfo: hasAcademicInfo ? AcademicInfo(
        gpaRequirement: nil,
        satRequirement: nil,
        actRequirement: nil,
        additionalRequirements: nil,
        address: nil,
        city: city,
        state: state,
        latitude: latitude,
        longitude: longitude,
        studentSize: studentSize,
        baseballFacilityAddress: nil,
        mascot: nil,
        undergradSize: nil,
        carnegieSize: nil,
        tuitionInState: nil,
        tuitionOutOfState: tuitionOOS,
        admissionRate: nil,
        distanceFromHome: nil
      ) : nil,
      amenities: nil,
      coachingPhilosophy: nil,
      coachingStyle: nil,
      recruitingApproach: nil,
      communicationStyle: nil,
      successMetrics: nil,
      familyUnitId: "family-1",
      createdBy: nil,
      updatedBy: nil,
      createdAt: "2025-01-01T00:00:00Z",
      updatedAt: "2026-01-01T00:00:00Z"
    )
  }

  // MARK: - Visited Analytics (real visits, not status)

  private func makeVisitInteraction(
    id: String = UUID().uuidString,
    schoolId: String,
    type: InteractionType = .inPersonVisit
  ) -> Interaction {
    Interaction(
      id: id,
      type: type,
      direction: .inbound,
      schoolId: schoolId,
      coachId: nil,
      subject: nil,
      content: nil,
      sentiment: nil,
      occurredAt: "2026-02-01T10:00:00Z",
      loggedBy: "user-1",
      attachments: nil,
      familyUnitId: "family-1",
      createdAt: "2026-02-01T10:00:00Z",
      updatedAt: nil
    )
  }

  func testVisitedCount_statusAloneNotCounted() async {
    mockService.stubbedSchools = [
      makeSchool(id: "1", status: "official_visit_scheduled"),
      makeSchool(id: "2", status: "committed"),
      makeSchool(id: "3", status: "official_visit_invited")
    ]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.visitedCount, 0)
  }

  func testVisitedCount_countsInPersonVisitInteraction() async {
    mockService.stubbedSchools = [makeSchool(id: "1"), makeSchool(id: "2")]
    mockInteractionsService.mockInteractions = [makeVisitInteraction(schoolId: "1")]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.visitedCount, 1)
    XCTAssertTrue(sut.visitedSchoolIds.contains("1"))
  }

  func testVisitedCount_excludesVirtualMeeting() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockInteractionsService.mockInteractions = [
      makeVisitInteraction(schoolId: "1", type: .virtualMeeting)
    ]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.visitedCount, 0)
  }

  func testVisitedCount_pastVisitEventCounts_futureDoesNot() async {
    mockService.stubbedSchools = [makeSchool(id: "1"), makeSchool(id: "2")]
    mockEventsService.stubbedEvents = [
      FullEvent.mock(id: "e1", type: "official_visit", startDate: "2020-01-01", schoolId: "1"),
      FullEvent.mock(id: "e2", type: "unofficial_visit", startDate: "2999-01-01", schoolId: "2")
    ]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.visitedCount, 1)
    XCTAssertTrue(sut.visitedSchoolIds.contains("1"))
    XCTAssertFalse(sut.visitedSchoolIds.contains("2"))
  }

  func testVisitedCount_dedupesInteractionAndEvent() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockInteractionsService.mockInteractions = [makeVisitInteraction(schoolId: "1")]
    mockEventsService.stubbedEvents = [
      FullEvent.mock(id: "e1", type: "official_visit", startDate: "2020-01-01", schoolId: "1")
    ]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.visitedCount, 1)
  }

  // MARK: - Contacted Analytics (any interaction, not status)

  func testContactedCount_countsAnyInteractionType() async {
    mockService.stubbedSchools = [makeSchool(id: "1"), makeSchool(id: "2"), makeSchool(id: "3")]
    mockInteractionsService.mockInteractions = [
      makeVisitInteraction(schoolId: "1", type: .inPersonVisit),
      makeVisitInteraction(schoolId: "2", type: .virtualMeeting)
    ]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.contactedCount, 2)
    XCTAssertTrue(sut.contactedSchoolIds.contains("1"))
    XCTAssertTrue(sut.contactedSchoolIds.contains("2"))
    XCTAssertFalse(sut.contactedSchoolIds.contains("3"))
  }

  func testContactedCount_statusAloneNotCounted() async {
    // A school parked at 'contacted' status but with zero interactions must NOT
    // count — the stat is activity-derived, not status-derived.
    mockService.stubbedSchools = [makeSchool(id: "1", status: "contacted")]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.contactedCount, 0)
  }

  func testContactedCount_dedupesMultipleInteractions() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockInteractionsService.mockInteractions = [
      makeVisitInteraction(schoolId: "1", type: .phoneCall),
      makeVisitInteraction(schoolId: "1", type: .email)
    ]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.contactedCount, 1)
  }

  // MARK: - Visit/contact signal payloads

  // Full interaction and event rows grow with the account; the list reads two or three columns of each.
  func testLoadSchools_fetchesSlimSignals_notFullInteractionsOrEvents() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]

    await sut.loadSchools()

    XCTAssertEqual(mockInteractionsService.fetchSchoolContactSignalsCallCount, 1)
    XCTAssertEqual(mockInteractionsService.fetchInteractionsCallCount, 0)
    XCTAssertEqual(mockEventsService.fetchVisitEventsCallCount, 1)
    XCTAssertEqual(mockEventsService.fetchEventsCallCount, 0)
  }

  func testVisitedCount_nonVisitEventDoesNotCount() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockEventsService.stubbedEvents = [
      FullEvent.mock(id: "e1", type: "camp", startDate: "2020-01-01", schoolId: "1")
    ]

    await sut.loadSchools()

    XCTAssertEqual(sut.analytics.visitedCount, 0)
  }

  func testLoadSchools_signalFetchesFail_listStillLoads() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockInteractionsService.shouldSucceed = false
    mockEventsService.shouldThrowFetchEvents = true

    await sut.loadSchools()

    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(sut.analytics.contactedCount, 0)
    XCTAssertEqual(sut.analytics.visitedCount, 0)
  }

  // MARK: - Loading Tests

  func testLoadSchools_Success() async {
    let schools = [makeSchool(id: "1"), makeSchool(id: "2")]
    mockService.stubbedSchools = schools

    await sut.loadSchools()

    XCTAssertEqual(sut.allSchools.count, 2)
    XCTAssertFalse(sut.isLoading)
    XCTAssertNil(sut.errorMessage)
    XCTAssertEqual(mockService.fetchSchoolsCallCount, 1)
  }

  func testLoadSchools_Failure() async {
    mockService.shouldThrowError = true

    await sut.loadSchools()

    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertFalse(sut.isLoading)
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.errorMessage, "Failed to load schools. Please try again.")
  }

  func testLoadSchools_NoFamilyUnit() async {
    mockFamilyManager.currentMember = nil

    await sut.loadSchools()

    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertEqual(sut.errorMessage, "Unable to load schools. Please try again.")
    XCTAssertEqual(mockService.fetchSchoolsCallCount, 0)
  }

  // MARK: - Search Tests

  func testSearch_ByName() {
    sut.allSchools = [
      makeSchool(id: "1", name: "Stanford University", location: "Stanford, CA", city: "Stanford", state: "CA"),
      makeSchool(id: "2", name: "Harvard University", location: "Cambridge, MA", city: "Cambridge", state: "MA"),
      makeSchool(id: "3", name: "MIT", location: "Cambridge, MA", city: "Cambridge", state: "MA")
    ]

    sut.filters.searchText = "stanford"

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.name, "Stanford University")
  }

  func testSearch_ByLocation() {
    sut.allSchools = [
      makeSchool(id: "1", name: "School A", location: "Stanford, CA"),
      makeSchool(id: "2", name: "School B", location: "Boston, MA")
    ]

    sut.filters.searchText = "boston"

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.name, "School B")
  }

  func testSearch_ByCity() {
    sut.allSchools = [
      makeSchool(id: "1", city: "Stanford"),
      makeSchool(id: "2", city: "Cambridge")
    ]

    sut.filters.searchText = "cambridge"

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.city, "Cambridge")
  }

  func testSearch_ByState() {
    sut.allSchools = [
      makeSchool(id: "1", name: "School A", location: "San Diego, CA", city: "San Diego", state: "CA"),
      makeSchool(id: "2", name: "School B", location: "Boston, MA", city: "Boston", state: "MA")
    ]

    sut.filters.searchText = "ca"

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.state, "CA")
  }

  func testSearch_ByConference() {
    sut.allSchools = [
      makeSchool(id: "1", conference: "Pac-12"),
      makeSchool(id: "2", conference: "Big Ten")
    ]

    sut.filters.searchText = "pac"

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.conference, "Pac-12")
  }

  func testSearch_ByNotes() {
    sut.allSchools = [
      makeSchool(id: "1", notes: "Great academic program"),
      makeSchool(id: "2", notes: "Strong athletics")
    ]

    sut.filters.searchText = "academic"

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.id, "1")
  }

  // MARK: - Filter Tests: Division

  func testFilter_Division() {
    sut.allSchools = [
      makeSchool(id: "1", division: "D1"),
      makeSchool(id: "2", division: "D2"),
      makeSchool(id: "3", division: "D3")
    ]

    sut.filters.division = .d1

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.division, "D1")
  }

  // MARK: - Filter Tests: Status

  func testFilter_Status() {
    sut.allSchools = [
      makeSchool(id: "1", status: "interested"),
      makeSchool(id: "2", status: "contacted"),
      makeSchool(id: "3", status: "offer_received")
    ]

    sut.filters.status = .contacted

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.status, "contacted")
  }

  // MARK: - Filter Tests: State

  func testFilter_State() {
    sut.allSchools = [
      makeSchool(id: "1", state: "CA"),
      makeSchool(id: "2", state: "NY"),
      makeSchool(id: "3", state: "CA")
    ]

    sut.filters.state = "CA"

    XCTAssertEqual(sut.filteredSchools.count, 2)
    XCTAssertTrue(sut.filteredSchools.allSatisfy { $0.state == "CA" })
  }

  // MARK: - Filter Tests: Favorites

  func testFilter_FavoritesOnly() {
    sut.allSchools = [
      makeSchool(id: "1", isFavorite: true),
      makeSchool(id: "2", isFavorite: false),
      makeSchool(id: "3", isFavorite: true)
    ]

    sut.filters.isFavoritesOnly = true

    XCTAssertEqual(sut.filteredSchools.count, 2)
    XCTAssertTrue(sut.filteredSchools.allSatisfy { $0.isFavorite })
  }

  // MARK: - Filter Tests: Distance

  func testFilter_Distance_WithHomeLocation() {
    sut.homeLocation = CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)
    sut.allSchools = [
      makeSchool(id: "1", latitude: 37.4275, longitude: -122.1697),
      makeSchool(id: "2", latitude: 42.3601, longitude: -71.0589)
    ]

    sut.filters.maxDistance = 50

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.id, "1")
  }

  func testFilter_Distance_WithoutHomeLocation() {
    sut.homeLocation = nil
    sut.allSchools = [
      makeSchool(id: "1", latitude: 37.4275, longitude: -122.1697),
      makeSchool(id: "2", latitude: 42.3601, longitude: -71.0589)
    ]

    sut.filters.maxDistance = 50

    XCTAssertEqual(sut.filteredSchools.count, 2)
  }

  // MARK: - Sort Tests

  func testSort_NameAZ() {
    sut.allSchools = [
      makeSchool(id: "1", name: "Yale"),
      makeSchool(id: "2", name: "Harvard"),
      makeSchool(id: "3", name: "MIT")
    ]

    sut.filters.sortBy = .nameAZ

    let names = sut.filteredSchools.map { $0.name }
    XCTAssertEqual(names, ["Harvard", "MIT", "Yale"])
  }

  // MARK: - Filter/Sort Tests: Personal Fit

  func testSort_personalFit_ordersStrongFirst() async {
    mockService.stubbedSchools = [
      makeSchool(id: "stretch", state: "MI", studentSize: 40000, tuitionOOS: 60000),
      makeSchool(id: "strong", state: "OH", studentSize: 3000, tuitionOOS: 10000)
    ]
    mockPreferenceService.fetchPreferencesResult = .success(
      PlayerDetails.fixture(schoolState: "OH", campusSizePreference: "small", costSensitivity: "high"))
    await sut.loadSchools()

    sut.filters.sortBy = .personalFit

    XCTAssertEqual(sut.filteredSchools.first?.id, "strong")
  }

  func testSort_Distance() {
    sut.homeLocation = CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)
    sut.allSchools = [
      makeSchool(id: "1", name: "Far", latitude: 42.3601, longitude: -71.0589),
      makeSchool(id: "2", name: "Near", latitude: 37.4275, longitude: -122.1697)
    ]

    sut.filters.sortBy = .distance

    let names = sut.filteredSchools.map { $0.name }
    XCTAssertEqual(names.first, "Near")
  }

  // MARK: - Delete Tests

  func testDelete_Success() async {
    let school = makeSchool(id: "school-1")
    sut.allSchools = [school]
    sut.confirmDelete(school: school)

    XCTAssertEqual(sut.schoolToDelete?.id, "school-1")
    XCTAssertTrue(sut.showDeleteConfirmation)

    await sut.deleteSchool()

    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertEqual(mockService.deleteSchoolCallCount, 1)
    XCTAssertNotNil(sut.successMessage)
    XCTAssertTrue(sut.showSuccessToast)
  }

  func testDelete_CascadeFallback() async {
    let school = makeSchool(id: "school-1")
    sut.allSchools = [school]
    mockService.simpleDeleteShouldFail = true
    sut.confirmDelete(school: school)

    await sut.deleteSchool()

    XCTAssertTrue(sut.allSchools.isEmpty)
    XCTAssertEqual(mockService.deleteSchoolCallCount, 1)
    XCTAssertEqual(mockService.cascadeDeleteSchoolCallCount, 1)
    XCTAssertNotNil(sut.successMessage)
  }

  func testDelete_Failure() async {
    let school = makeSchool(id: "school-1")
    sut.allSchools = [school]
    mockService.shouldThrowError = true
    mockService.stubbedDeleteResult = DeleteResult(isCascadeUsed: false, deletedInteractions: 0, deletedNotes: 0)
    sut.confirmDelete(school: school)

    await sut.deleteSchool()

    XCTAssertFalse(sut.allSchools.isEmpty)
    XCTAssertNotNil(sut.deleteErrorMessage)
  }

  // MARK: - Toggle Favorite Tests

  func testToggleFavorite_Success() async {
    let school = makeSchool(id: "school-1", isFavorite: false)
    sut.allSchools = [school]

    await sut.toggleFavorite(school: school)

    XCTAssertTrue(sut.allSchools.first!.isFavorite)
    XCTAssertEqual(mockService.toggleFavoriteCallCount, 1)
    XCTAssertNil(sut.errorMessage)
  }

  func testToggleFavorite_FailureRevertsChange() async {
    let school = makeSchool(id: "school-1", isFavorite: false)
    sut.allSchools = [school]
    mockService.shouldThrowError = true

    await sut.toggleFavorite(school: school)

    XCTAssertFalse(sut.allSchools.first!.isFavorite)
    XCTAssertNotNil(sut.errorMessage)
  }

  // MARK: - Clear Filters Tests

  func testClearFilters() {
    sut.filters.searchText = "test"
    sut.filters.division = .d1
    sut.filters.status = .contacted
    sut.filters.state = "CA"
    sut.filters.isFavoritesOnly = true
    sut.filters.maxDistance = 100
    let originalSort = sut.filters.sortBy

    sut.clearFilters()

    XCTAssertTrue(sut.filters.searchText.isEmpty)
    XCTAssertNil(sut.filters.division)
    XCTAssertNil(sut.filters.status)
    XCTAssertNil(sut.filters.state)
    XCTAssertFalse(sut.filters.isFavoritesOnly)
    XCTAssertNil(sut.filters.maxDistance)
    XCTAssertEqual(sut.filters.sortBy, originalSort)
  }

  // MARK: - Computed Properties Tests

  func testAvailableStates() {
    sut.allSchools = [
      makeSchool(id: "1", state: "CA"),
      makeSchool(id: "2", state: "NY"),
      makeSchool(id: "3", state: "CA"),
      makeSchool(id: "4", state: "TX")
    ]

    let states = sut.availableStates

    XCTAssertEqual(states.count, 3)
    XCTAssertTrue(states.contains("CA"))
    XCTAssertTrue(states.contains("NY"))
    XCTAssertTrue(states.contains("TX"))
    XCTAssertEqual(states, states.sorted())
  }

  func testResultCount() {
    sut.allSchools = [
      makeSchool(id: "1", division: "D1"),
      makeSchool(id: "2", division: "D2")
    ]
    sut.filters.division = .d1

    XCTAssertEqual(sut.resultCount, 1)
  }

  func testActiveFilterCount() {
    XCTAssertEqual(sut.activeFilterCount, 0)

    sut.filters.searchText = "test"
    XCTAssertEqual(sut.activeFilterCount, 1)

    sut.filters.division = .d1
    XCTAssertEqual(sut.activeFilterCount, 2)

    sut.filters.isFavoritesOnly = true
    XCTAssertEqual(sut.activeFilterCount, 3)

    sut.filters.maxDistance = 100
    XCTAssertEqual(sut.activeFilterCount, 4)
  }

  func testShowWarningBanner() {
    sut.allSchools = Array(repeating: makeSchool(id: "1"), count: 29)
    XCTAssertFalse(sut.showWarningBanner)

    sut.allSchools = Array(repeating: makeSchool(id: "1"), count: 30)
    XCTAssertTrue(sut.showWarningBanner)
  }

  // MARK: - Cached filteredSchools Staleness Tests
  // filteredSchools is a cached stored property (Phase 3.3), recomputed via
  // didSet on allSchools/filters and homeLocation's setter — not read live.
  // These tests exist to catch a missed invalidation hook, which would silently
  // leave filteredSchools stale after a mutation.

  func testFilteredSchools_UpdatesWhenAllSchoolsReassigned_WithoutTouchingFilters() {
    sut.allSchools = [makeSchool(id: "1", division: "D1")]
    sut.filters.division = .d1
    XCTAssertEqual(sut.filteredSchools.count, 1)

    // Reassign allSchools wholesale (e.g. a reload) without touching filters again.
    sut.allSchools = [
      makeSchool(id: "2", division: "D1"),
      makeSchool(id: "3", division: "D2")
    ]

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.id, "2")
  }

  func testFilteredSchools_UpdatesAfterDeleteWithoutExplicitRecompute() async {
    let keep = makeSchool(id: "keep", isFavorite: true)
    let remove = makeSchool(id: "remove", isFavorite: true)
    sut.allSchools = [keep, remove]
    sut.filters.isFavoritesOnly = true
    XCTAssertEqual(sut.filteredSchools.count, 2)

    sut.confirmDelete(school: remove)
    await sut.deleteSchool()

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.id, "keep")
  }

  func testFilteredSchools_UpdatesAfterToggleFavoriteWithoutExplicitRecompute() async {
    let school = makeSchool(id: "1", isFavorite: false)
    sut.allSchools = [school]
    sut.filters.isFavoritesOnly = true
    XCTAssertEqual(sut.filteredSchools.count, 0)

    await sut.toggleFavorite(school: school)

    XCTAssertEqual(sut.filteredSchools.count, 1)
  }

  func testFilteredSchools_UpdatesWhenHomeLocationSetAfterDistanceFilter() {
    sut.allSchools = [
      makeSchool(id: "1", latitude: 37.4275, longitude: -122.1697),
      makeSchool(id: "2", latitude: 42.3601, longitude: -71.0589)
    ]
    sut.filters.maxDistance = 50
    // No home location yet — distance filter is a no-op per existing behavior.
    XCTAssertEqual(sut.filteredSchools.count, 2)

    sut.homeLocation = CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)

    XCTAssertEqual(sut.filteredSchools.count, 1)
    XCTAssertEqual(sut.filteredSchools.first?.id, "1")
  }

  // MARK: - List Fetch Caching Tests (Phase 3.6)

  func testLoadSchools_SecondLoad_UsesCacheAndSkipsService() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]

    await sut.loadSchools()
    XCTAssertEqual(mockService.fetchSchoolsCallCount, 1)

    mockService.stubbedSchools = [makeSchool(id: "2")]
    await sut.loadSchools()

    // Second load reads the cache — service not called again, list unchanged.
    XCTAssertEqual(mockService.fetchSchoolsCallCount, 1)
    XCTAssertEqual(sut.allSchools.first?.id, "1")
  }

  func testDeleteSchool_InvalidatesListCache_NextLoadRefetches() async {
    let school = makeSchool(id: "1")
    mockService.stubbedSchools = [school]
    await sut.loadSchools()
    XCTAssertEqual(mockService.fetchSchoolsCallCount, 1)

    sut.confirmDelete(school: school)
    await sut.deleteSchool()

    mockService.stubbedSchools = []
    await sut.loadSchools()

    XCTAssertEqual(mockService.fetchSchoolsCallCount, 2)
  }

  func testToggleFavorite_InvalidatesListCache_NextLoadRefetches() async {
    let school = makeSchool(id: "1", isFavorite: false)
    mockService.stubbedSchools = [school]
    await sut.loadSchools()
    XCTAssertEqual(mockService.fetchSchoolsCallCount, 1)

    await sut.toggleFavorite(school: school)

    mockService.stubbedSchools = [makeSchool(id: "1", isFavorite: true)]
    await sut.loadSchools()

    XCTAssertEqual(mockService.fetchSchoolsCallCount, 2)
  }

  func testAddSchoolViewModel_CreateSchool_InvalidatesSchoolsListCache() async throws {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    await sut.loadSchools()
    XCTAssertEqual(mockService.fetchSchoolsCallCount, 1)

    // Simulate what AddSchoolViewModel does on successful creation: invalidate
    // the same cache key via the shared ListCacheKeys builder.
    await mockCache.remove(forKey: ListCacheKeys.schools(familyUnitId: "family-1"))

    mockService.stubbedSchools = [makeSchool(id: "1"), makeSchool(id: "2")]
    await sut.loadSchools()

    XCTAssertEqual(mockService.fetchSchoolsCallCount, 2)
    XCTAssertEqual(sut.allSchools.count, 2)
  }

  // MARK: - Preference Loading Tests

  func testLoadSchools_loadsHomeLocation_whenLocationCategoryReturnsCoordinates() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    var homeLocation = HomeLocation()
    homeLocation.latitude = 37.3861
    homeLocation.longitude = -122.0839
    mockPreferenceService.fetchPreferencesResultByCategory[.location] = .success(homeLocation)

    await sut.loadSchools()

    XCTAssertNotNil(sut.homeLocation)
    XCTAssertEqual(sut.homeLocation?.latitude ?? 0, 37.3861, accuracy: 0.0001)
  }

  func testLoadSchools_fetchesBothLocationAndPlayerCategories() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    var homeLocation = HomeLocation()
    homeLocation.latitude = 37.3861
    homeLocation.longitude = -122.0839
    mockPreferenceService.fetchPreferencesResultByCategory[.location] = .success(homeLocation)
    mockPreferenceService.fetchPreferencesResultByCategory[.player] = .success(
      PlayerDetails.fixture(schoolState: "CA"))

    await sut.loadSchools()

    let categories = mockPreferenceService.fetchPreferencesCalls.map(\.category)
    XCTAssertTrue(categories.contains(.location), "Expected .location category to be fetched")
    XCTAssertTrue(categories.contains(.player), "Expected .player category to be fetched")
    // Both stubs applied independently — home location populated despite player stub also being set.
    XCTAssertNotNil(sut.homeLocation)
  }

  // MARK: - Distance Caching Tests

  func testCachedDistance() {
    let home = CLLocationCoordinate2D(latitude: 37.3861, longitude: -122.0839)
    let school = makeSchool(id: "1", latitude: 37.4275, longitude: -122.1697)

    let distance1 = sut.cachedDistance(for: school, from: home)
    let distance2 = sut.cachedDistance(for: school, from: home)

    XCTAssertNotNil(distance1)
    XCTAssertEqual(distance1, distance2)
  }

  // MARK: - School Export Tests

  private static let exportHeader =
    "School Name,Division,Conference,Location,Status,Coaches,Interactions,Offer Type,Scholarship %,Offer Status,Deadline,Pros,Cons\n"

  private func makeOffer(
    id: String = "offer-1",
    schoolId: String,
    offerType: OfferType = .scholarship,
    scholarshipPercentage: Int? = 50,
    deadlineDate: String? = "2026-06-01",
    status: OfferStatus = .pending
  ) -> Offer {
    Offer(
      id: id,
      userId: "user-1",
      schoolId: schoolId,
      offerType: offerType,
      scholarshipAmount: nil,
      scholarshipPercentage: scholarshipPercentage,
      offerDate: "2026-01-01T00:00:00Z",
      deadlineDate: deadlineDate,
      status: status,
      conditions: nil,
      notes: nil,
      createdAt: "2026-01-01T00:00:00Z",
      updatedAt: "2026-01-01T00:00:00Z"
    )
  }

  private func makeCoach(id: String = UUID().uuidString, schoolId: String) -> Coach {
    Coach(
      id: id,
      firstName: "Jane",
      lastName: "Doe",
      schoolId: schoolId,
      createdAt: "2026-01-01T00:00:00Z",
      updatedAt: "2026-01-01T00:00:00Z"
    )
  }

  func testPrepareSchoolExport_generatesCSVWithHeaderAndRows() async {
    mockService.stubbedSchools = [
      makeSchool(id: "1", name: "Stanford University", location: "Stanford, CA", division: "D1", conference: "Pac-12", status: "interested")
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.hasPrefix(Self.exportHeader) ?? false)
    XCTAssertTrue(csv?.contains("Stanford University,D1,Pac-12,\"Stanford, CA\",Interested,0,0,,,,,,\n") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_includesCoachAndInteractionCounts() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockInteractionsService.mockInteractions = [
      makeVisitInteraction(schoolId: "1", type: .phoneCall),
      makeVisitInteraction(schoolId: "1", type: .email)
    ]
    mockCoachesService.stubbedCoaches = [makeCoach(schoolId: "1"), makeCoach(schoolId: "1")]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertEqual(mockCoachesService.lastFetchCoachesSchoolIds, ["1"])
    XCTAssertTrue(csv?.contains(",2,2,") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_includesOfferDetails() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockOffersService.stubbedOffers = [
      makeOffer(schoolId: "1", offerType: .fullRide, scholarshipPercentage: 100, deadlineDate: "2026-06-01", status: .accepted)
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.contains("Full ride,100%,Accepted,") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_fetchesOffersScopedByFamilyUnit_notSelectedUserOnly() async {
    // A family with two athletes: the export must include offers on BOTH, not just the
    // currently-selected athlete's own userId (web scopes offers by family_unit_id).
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockOffersService.stubbedOffers = [
      makeOffer(id: "offer-mine", schoolId: "1"),
      makeOffer(id: "offer-sibling", schoolId: "1")
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()

    XCTAssertEqual(mockOffersService.lastFetchOffersFamilyUnitId, "family-1")
    XCTAssertEqual(mockOffersService.fetchOffersByFamilyCallCount, 1)
    XCTAssertEqual(mockOffersService.fetchOffersCallCount, 0)

    if let url = sut.exportFileURL { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_deadlineDate_notShiftedByUTCParsing() async {
    // Regression: `Offer.displayDeadlineDate` parses date-only strings at UTC midnight,
    // which renders the previous calendar day in negative-UTC-offset timezones (every US
    // timezone). The export must show the deadline's own calendar date, not a UTC-shifted one.
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockOffersService.stubbedOffers = [makeOffer(schoolId: "1", deadlineDate: "2026-06-01")]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    let expectedDeadline = DateFormatter.localizedString(
      from: DateComponents(calendar: .current, year: 2026, month: 6, day: 1).date!,
      dateStyle: .short,
      timeStyle: .none
    )
    XCTAssertTrue(csv?.contains(expectedDeadline) ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testCleanupExport_ignoresMismatchedURL_doesNotClearCurrentExport() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    await sut.loadSchools()
    await sut.prepareSchoolExport()
    let currentURL = try? XCTUnwrap(sut.exportFileURL)
    let staleURL = FileManager.default.temporaryDirectory.appendingPathComponent("stale-\(UUID()).csv")

    sut.cleanupExport(url: staleURL)

    XCTAssertNotNil(sut.exportFileURL)
    XCTAssertEqual(sut.exportFileURL, currentURL)

    if let currentURL { sut.cleanupExport(url: currentURL) }
  }

  func testPrepareSchoolExport_noOffer_leavesOfferColumnsEmpty() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.contains(",0,0,,,,,,\n") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_coachAndOfferFetchFailure_degradesGracefully() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    mockCoachesService.shouldThrowFetchCoaches = true
    mockOffersService.shouldThrowFetchError = true
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertNotNil(url)
    XCTAssertTrue(csv?.contains(",0,0,,,,,,\n") ?? false)
    // Export still succeeds and produces a file, but the empty coach/offer columns are
    // unconfirmed (fetch failed) rather than a genuine zero — the user must be told.
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertTrue(sut.errorMessage?.contains("coach") ?? false)
    XCTAssertTrue(sut.errorMessage?.contains("offer") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_allFetchesSucceed_leavesErrorMessageNil() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)

    XCTAssertNil(sut.errorMessage)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_escapesCommasAndQuotes() async {
    mockService.stubbedSchools = [
      makeSchool(id: "1", notes: nil, pros: ["Great \"D1\" program, strong academics"])
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.contains("\"Great \"\"D1\"\" program, strong academics\"") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_neutralizesFormulaInjection() async {
    mockService.stubbedSchools = [
      makeSchool(id: "1", cons: ["=SUM(A1:A10)"])
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.contains("'=SUM(A1:A10)") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_neutralizesTabAndCRPrefixedFormula() async {
    mockService.stubbedSchools = [
      makeSchool(id: "1", pros: ["\t=SUM(A1:A10)"], cons: ["\r=HYPERLINK(\"evil\")"])
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.contains("'\t=SUM(A1:A10)") ?? false)
    XCTAssertTrue(csv?.contains("'\r=HYPERLINK") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_carriageReturnOnlyNote_isQuoted() async {
    mockService.stubbedSchools = [
      makeSchool(id: "1", pros: ["Line one\rLine two"])
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.contains("\"Line one\rLine two\"") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_emptyList_headerOnly() async {
    mockService.stubbedSchools = []
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertEqual(csv, Self.exportHeader)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_prosAndCons_semicolonJoined() async {
    mockService.stubbedSchools = [
      makeSchool(id: "1", pros: ["Great facilities", "Strong academics"], cons: ["Far from home"])
    ]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let url = try? XCTUnwrap(sut.exportFileURL)
    let csv = try? String(contentsOf: XCTUnwrap(url), encoding: .utf8)

    XCTAssertTrue(csv?.contains("Great facilities; Strong academics,Far from home\n") ?? false)

    if let url { sut.cleanupExport(url: url) }
  }

  func testPrepareSchoolExport_concurrentExports_produceDistinctURLs() async {
    mockService.stubbedSchools = [makeSchool(id: "1")]
    await sut.loadSchools()

    await sut.prepareSchoolExport()
    let firstURL = try? XCTUnwrap(sut.exportFileURL)
    await sut.prepareSchoolExport()
    let secondURL = try? XCTUnwrap(sut.exportFileURL)

    XCTAssertNotEqual(firstURL, secondURL)

    if let firstURL { sut.cleanupExport(url: firstURL) }
    if let secondURL { sut.cleanupExport(url: secondURL) }
  }
}

private extension PlayerDetails {
  /// Test-only fixture for the Personal Fit signals `SchoolsListViewModel` reads from the athlete profile.
  static func fixture(
    schoolState: String? = nil,
    campusSizePreference: String? = nil,
    costSensitivity: String? = nil
  ) -> PlayerDetails {
    var details = PlayerDetails()
    details.schoolState = schoolState
    details.campusSizePreference = campusSizePreference
    details.costSensitivity = costSensitivity
    return details
  }
}
