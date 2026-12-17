import XCTest
import CoreLocation
@testable import TheRecruitingCompass

@MainActor
final class SchoolDetailViewModelPhase1Tests: XCTestCase {
  nonisolated deinit {}
  var viewModel: SchoolDetailViewModel!
  var mockSchoolsService: MockSchoolsService!
  var mockAuthManager: MockAuthManager!
  var mockFamilyManager: FamilyManager!
  var mockCoachesService: MockCoachesService!
  var mockPreferenceService: MockPreferenceManager!
  var mockCollegeService: MockCollegeScorecardService!

  override func setUp() async throws {
    mockSchoolsService = MockSchoolsService()
    mockAuthManager = MockAuthManager()
    mockFamilyManager = FamilyManager.shared
    mockCoachesService = MockCoachesService()
    mockPreferenceService = MockPreferenceManager()
    mockCollegeService = MockCollegeScorecardService()

    // Set up authenticated user
    mockAuthManager.user = User(
      id: "user-1",
      email: "test@example.com",
      emailConfirmedAt: "2024-01-01T00:00:00Z",
      fullName: nil,
      createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z",
      role: nil,
      dateOfBirth: nil
    )

    // Set up family unit
    mockFamilyManager.familyUnit = FamilyUnit(
      id: "family-1",
      createdByUserId: "user-1",
      familyName: "Test Family",
      familyCode: nil,
      codeGeneratedAt: nil,
      createdAt: "2025-01-01T00:00:00Z",
      updatedAt: "2025-01-01T00:00:00Z",
      homeLatitude: nil,
      homeLongitude: nil
    )

    viewModel = SchoolDetailViewModel(
      schoolId: "school-1",
      schoolsService: mockSchoolsService,
      authManager: mockAuthManager,
      familyManager: mockFamilyManager,
      collegeService: mockCollegeService,
      coachesService: mockCoachesService,
      preferenceService: mockPreferenceService,
      cache: InMemoryCache()
    )
  }

  override func tearDown() async throws {
    viewModel = nil
    mockSchoolsService = nil
    mockAuthManager = nil
    mockFamilyManager.familyUnit = nil
    mockCoachesService = nil
    mockPreferenceService = nil
    mockCollegeService = nil
  }

  // MARK: - Load School Tests

  func testLoadSchool_Success() async {
    // Given
    let mockSchool = createMockSchool()
    let mockHistory = [
      createMockStatusHistory(
        id: "history-1",
        previousStatus: "interested",
        newStatus: "contacted"
      )
    ]
    mockSchoolsService.stubbedSchool = mockSchool
    mockSchoolsService.stubbedStatusHistory = mockHistory

    // When
    await viewModel.loadSchool()

    // Then
    XCTAssertNotNil(viewModel.school)
    XCTAssertEqual(viewModel.school?.id, "school-1")
    XCTAssertEqual(viewModel.school?.name, "Test University")
    XCTAssertEqual(viewModel.statusHistory.count, 1)
    XCTAssertNil(viewModel.errorMessage)
    XCTAssertFalse(viewModel.isLoading)
  }

  func testLoadSchool_SetsLoadingState() async {
    // Given
    mockSchoolsService.stubbedSchool = createMockSchool()
    mockSchoolsService.stubbedStatusHistory = []
    mockSchoolsService.delayDuration = 0.1

    // When
    let task = Task {
      await viewModel.loadSchool()
    }

    // Give async task time to start
    try? await Task.sleep(nanoseconds: 10_000_000) // 0.01 seconds

    // Then - Should be loading during execution
    XCTAssertTrue(viewModel.isLoading)

    await task.value

    // Then - Should not be loading after completion
    XCTAssertFalse(viewModel.isLoading)
  }

  func testLoadSchool_NoFamily_ShowsError() async {
    // Given
    mockFamilyManager.familyUnit = nil
    mockFamilyManager.currentMember = nil

    // When
    await viewModel.loadSchool()

    // Then
    XCTAssertNil(viewModel.school)
    XCTAssertEqual(viewModel.errorMessage, "No active family")
    XCTAssertFalse(viewModel.isLoading)
  }

  func testLoadSchool_Failure_ShowsError() async {
    // Given
    mockSchoolsService.shouldSucceed = false

    // When
    await viewModel.loadSchool()

    // Then
    XCTAssertNil(viewModel.school)
    XCTAssertNotNil(viewModel.errorMessage)
    XCTAssertTrue(viewModel.errorMessage?.contains("Failed to load school") ?? false)
    XCTAssertFalse(viewModel.isLoading)
  }

  func testLoadSchool_LoadsStatusHistory() async {
    // Given
    let mockSchool = createMockSchool()
    let mockHistory = [
      createMockStatusHistory(
        id: "history-1",
        previousStatus: "interested",
        newStatus: "contacted"
      ),
      createMockStatusHistory(
        id: "history-2",
        previousStatus: "contacted",
        newStatus: "visited"
      )
    ]
    mockSchoolsService.stubbedSchool = mockSchool
    mockSchoolsService.stubbedStatusHistory = mockHistory

    // When
    await viewModel.loadSchool()

    // Then
    XCTAssertEqual(viewModel.statusHistory.count, 2, "statusHistory should have 2 items from mock")
    guard viewModel.statusHistory.count >= 2 else {
      XCTFail("statusHistory has only \(viewModel.statusHistory.count) items; check cache isolation or mock")
      return
    }
    XCTAssertEqual(viewModel.statusHistory[0].id, "history-1")
    XCTAssertEqual(viewModel.statusHistory[1].id, "history-2")
  }

  func testLoadPersonalFit_computesFromProfileAndSchool() async {
    // Given a school in OH with size/tuition, and an in-state athlete
    mockSchoolsService.stubbedSchool = makeSchool(state: "OH", studentSize: 3000, tuitionOOS: 15000)
    mockSchoolsService.stubbedStatusHistory = []
    mockPreferenceService.fetchPreferencesResult = .success(
      PlayerDetails.fixture(schoolState: "OH", campusSizePreference: "small", costSensitivity: "high"))

    await viewModel.loadSchool()

    XCTAssertEqual(viewModel.personalFit?.availableSignals, 3)
    XCTAssertEqual(viewModel.personalFit?.location.strength, .strong)
  }

  func testLoadPersonalFit_noProfile_signalsUnknown() async {
    mockSchoolsService.stubbedSchool = makeSchool(state: "OH", studentSize: 3000, tuitionOOS: 15000)
    mockSchoolsService.stubbedStatusHistory = []
    mockPreferenceService.fetchPreferencesResult = .success(Optional<PlayerDetails>.none)

    await viewModel.loadSchool()

    XCTAssertEqual(viewModel.personalFit?.availableSignals, 0)
  }

  func testLookupCollegeData_recomputesPersonalFit() async {
    // Given a school missing size/tuition (campus + cost signals start unknown)
    // and an athlete profile that already has preferences set for all three signals.
    mockSchoolsService.stubbedSchool = makeSchool(state: "OH")
    mockSchoolsService.stubbedStatusHistory = []
    mockPreferenceService.fetchPreferencesResult = .success(
      PlayerDetails.fixture(schoolState: "OH", campusSizePreference: "small", costSensitivity: "high"))

    await viewModel.loadSchool()

    XCTAssertEqual(viewModel.personalFit?.availableSignals, 1, "only location is known before the lookup")
    XCTAssertEqual(viewModel.personalFit?.campusSize.strength, .unknown)
    XCTAssertEqual(viewModel.personalFit?.cost.strength, .unknown)

    // When College Scorecard lookup succeeds and merges size/tuition into the school
    mockCollegeService.stubbedResult = CollegeDataResult(
      id: "1",
      name: "Test University",
      website: nil,
      address: nil,
      city: nil,
      state: "OH",
      studentSize: 3000,
      carnegieSize: nil,
      admissionRate: nil,
      tuitionInState: nil,
      tuitionOutOfState: 15000,
      latitude: nil,
      longitude: nil
    )
    mockSchoolsService.stubbedSchool = makeSchool(state: "OH", studentSize: 3000, tuitionOOS: 15000)

    await viewModel.lookupCollegeData()

    // Then Personal Fit is recomputed against the now-populated academic info,
    // without requiring the screen to be re-entered.
    XCTAssertEqual(viewModel.personalFit?.availableSignals, 3)
    XCTAssertNotEqual(viewModel.personalFit?.campusSize.strength, .unknown)
    XCTAssertNotEqual(viewModel.personalFit?.cost.strength, .unknown)
  }

  func testLoadSchool_LoadsCoachesInParallel() async {
    // Given
    let mockSchool = createMockSchool()
    let mockCoaches = [
      Coach(
        id: "coach-1",
        firstName: "John",
        lastName: "Smith",
        email: "john@school.edu",
        phone: "555-1234",
        position: "head",
        schoolId: "school-1",
        twitterHandle: nil,
        instagramHandle: nil,
        notes: nil,
        lastContactDate: nil,
        createdAt: "2024-01-01T00:00:00Z",
        updatedAt: "2024-01-01T00:00:00Z"
      )
    ]
    mockSchoolsService.stubbedSchool = mockSchool
    mockSchoolsService.stubbedStatusHistory = []
    mockCoachesService.mockCoaches = mockCoaches
    mockCoachesService.shouldSucceed = true

    // When
    await viewModel.loadSchool()

    // Then
    XCTAssertNotNil(viewModel.school)
    XCTAssertEqual(viewModel.coaches.count, 1)
    XCTAssertEqual(viewModel.coaches.first?.id, "coach-1")
  }

  func testLoadSchool_ClearsErrorMessage() async {
    // Given
    viewModel.errorMessage = "Previous error"
    mockSchoolsService.stubbedSchool = createMockSchool()
    mockSchoolsService.stubbedStatusHistory = []

    // When
    await viewModel.loadSchool()

    // Then
    XCTAssertNil(viewModel.errorMessage)
  }

  // MARK: - Update Status Tests

  func testUpdateStatus_Success() async {
    // Given
    let initialSchool = createMockSchool(status: "interested")
    let updatedSchool = createMockSchool(status: "contacted")
    let newHistory = [
      createMockStatusHistory(
        id: "history-1",
        previousStatus: "interested",
        newStatus: "contacted"
      )
    ]

    viewModel.school = initialSchool
    mockSchoolsService.stubbedSchool = updatedSchool
    mockSchoolsService.stubbedStatusHistory = newHistory

    // When
    await viewModel.updateStatus(to: .contacted)

    // Then
    XCTAssertEqual(viewModel.school?.status, "contacted")
    XCTAssertEqual(viewModel.statusHistory.count, 1)
    XCTAssertFalse(viewModel.isUpdatingStatus)
    XCTAssertNil(viewModel.errorMessage)
  }

  func testUpdateStatus_fromUnknownServerStatus_recordsUnknownPreviousAndAllowsResearching() async {
    viewModel.school = createMockSchool(status: "some_future_status")
    mockSchoolsService.stubbedSchool = createMockSchool(status: "researching")

    await viewModel.updateStatus(to: .researching)

    XCTAssertEqual(mockSchoolsService.updateStatusCallCount, 1, "picking Researching must not be a no-op")
    XCTAssertEqual(mockSchoolsService.lastPreviousStatus, .unknown)
  }

  func testUpdateStatus_SameStatus_NoOp() async {
    // Given
    let school = createMockSchool(status: "interested")
    viewModel.school = school
    let callCountBefore = mockSchoolsService.updateStatusCallCount

    // When
    await viewModel.updateStatus(to: .interested)

    // Then
    XCTAssertEqual(mockSchoolsService.updateStatusCallCount, callCountBefore)
    XCTAssertFalse(viewModel.isUpdatingStatus)
  }

  func testUpdateStatus_reactivateFromNotPursuing_restoresPriorStage() async {
    // Reopening from the off-ramp routes through the reactivate RPC, which
    // restores the pre-park stage (here: visiting) rather than researching.
    viewModel.school = createMockSchool(status: "not_pursuing")
    mockSchoolsService.stubbedSchool = createMockSchool(status: "not_pursuing")
    mockSchoolsService.stubbedReactivateStatus = .visiting
    mockSchoolsService.stubbedStatusHistory = []
    let updateCountBefore = mockSchoolsService.updateStatusCallCount

    await viewModel.updateStatus(to: .researching)

    XCTAssertEqual(mockSchoolsService.reactivateSchoolCallCount, 1)
    XCTAssertEqual(mockSchoolsService.updateStatusCallCount, updateCountBefore)
    XCTAssertEqual(viewModel.school?.status, "visiting")
    XCTAssertNil(viewModel.errorMessage)
  }

  func testUpdateStatus_normalTransition_doesNotReactivate() async {
    viewModel.school = createMockSchool(status: "researching")
    mockSchoolsService.stubbedSchool = createMockSchool(status: "contacted")
    mockSchoolsService.stubbedStatusHistory = []

    await viewModel.updateStatus(to: .contacted)

    XCTAssertEqual(mockSchoolsService.reactivateSchoolCallCount, 0)
    XCTAssertEqual(viewModel.school?.status, "contacted")
  }

  func testUpdateStatus_Failure_ShowsError() async {
    // Given
    let school = createMockSchool(status: "interested")
    viewModel.school = school
    mockSchoolsService.shouldSucceed = false

    // When
    await viewModel.updateStatus(to: .contacted)

    // Then
    XCTAssertEqual(viewModel.errorMessage, "Failed to update status")
    XCTAssertFalse(viewModel.isUpdatingStatus)
  }

  func testUpdateStatus_SetsLoadingState() async {
    // Given
    let school = createMockSchool(status: "interested")
    viewModel.school = school
    mockSchoolsService.stubbedSchool = school
    mockSchoolsService.stubbedStatusHistory = []
    mockSchoolsService.delayDuration = 0.1

    // When
    let task = Task {
      await viewModel.updateStatus(to: .contacted)
    }

    // Give async task time to start
    try? await Task.sleep(nanoseconds: 10_000_000) // 0.01 seconds

    // Then
    XCTAssertTrue(viewModel.isUpdatingStatus)

    await task.value

    XCTAssertFalse(viewModel.isUpdatingStatus)
  }

  func testUpdateStatus_NoSchool_NoOp() async {
    // Given
    viewModel.school = nil

    // When
    await viewModel.updateStatus(to: .contacted)

    // Then
    XCTAssertEqual(mockSchoolsService.updateStatusCallCount, 0)
  }

  // MARK: - Toggle Favorite Tests

  func testToggleFavorite_OptimisticUpdate() async {
    // Given
    let school = createMockSchool(isFavorite: false)
    viewModel.school = school
    mockSchoolsService.shouldSucceed = true

    // When
    await viewModel.toggleFavorite()

    // Then
    XCTAssertTrue(viewModel.school?.isFavorite ?? false)
    XCTAssertNil(viewModel.errorMessage)
  }

  func testToggleFavorite_TogglesFromTrueToFalse() async {
    // Given
    let school = createMockSchool(isFavorite: true)
    viewModel.school = school
    mockSchoolsService.shouldSucceed = true

    // When
    await viewModel.toggleFavorite()

    // Then
    XCTAssertFalse(viewModel.school?.isFavorite ?? true)
    XCTAssertNil(viewModel.errorMessage)
  }

  func testToggleFavorite_secondTapWhileSavingIsIgnored() async {
    viewModel.school = createMockSchool(isFavorite: false)
    let gate = AsyncGate()
    mockSchoolsService.toggleFavoriteGate = { await gate.wait() }

    let save = Task { await viewModel.toggleFavorite() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "the save never started")
    await viewModel.toggleFavorite()

    XCTAssertEqual(mockSchoolsService.toggleFavoriteCallCount, 1)
    XCTAssertTrue(viewModel.school?.isFavorite ?? false)
    gate.open()
    await save.value
  }

  func testToggleFavorite_RevertOnError() async {
    // Given
    let school = createMockSchool(isFavorite: false)
    viewModel.school = school
    mockSchoolsService.shouldThrowError = true

    // When
    await viewModel.toggleFavorite()

    // Then - Should revert to original state
    XCTAssertFalse(viewModel.school?.isFavorite ?? true)
    XCTAssertEqual(viewModel.errorMessage, "Failed to update favorite")
  }

  func testToggleFavorite_NoSchool_NoOp() async {
    // Given
    viewModel.school = nil

    // When
    await viewModel.toggleFavorite()

    // Then
    XCTAssertEqual(mockSchoolsService.toggleFavoriteCallCount, 0)
  }

  // MARK: - Load Home Location Tests

  func testLoadHomeLocation_setsCoordinate_whenPreferencesHaveLatLon() async {
    mockPreferenceService.fetchPreferencesResult = .success(
      HomeLocation(address: nil, city: nil, state: nil, zip: nil,
                   latitude: 40.7128, longitude: -74.0060)
    )

    await viewModel.loadHomeLocation()

    XCTAssertEqual(viewModel.homeCoordinate?.latitude, 40.7128)
    XCTAssertEqual(viewModel.homeCoordinate?.longitude, -74.0060)
    XCTAssertTrue(mockPreferenceService.fetchPreferencesCalls.contains { $0.category == .location })
  }

  func testLoadHomeLocation_nil_whenLongitudeMissing() async {
    mockPreferenceService.fetchPreferencesResult = .success(
      HomeLocation(address: nil, city: nil, state: nil, zip: nil,
                   latitude: 40.7128, longitude: nil)
    )

    await viewModel.loadHomeLocation()

    XCTAssertNil(viewModel.homeCoordinate)
  }

  func testLoadHomeLocation_nil_whenNoPreferences() async {
    mockPreferenceService.fetchPreferencesResult = .success(Optional<HomeLocation>.none as Any?)

    await viewModel.loadHomeLocation()

    XCTAssertNil(viewModel.homeCoordinate)
  }

  func testLoadHomeLocation_nil_andDoesNotThrow_whenFetchFails() async {
    mockPreferenceService.fetchPreferencesResult = .failure(
      NSError(domain: "test", code: 1)
    )

    await viewModel.loadHomeLocation()

    XCTAssertNil(viewModel.homeCoordinate)
  }

  // MARK: - Helper Methods

  private func createMockSchool(
    status: String = "interested",
    isFavorite: Bool = false
  ) -> School {
    School(
      id: "school-1",
      userId: "user-1",
      name: "Test University",
      location: "Test City, TS",
      city: "Test City",
      state: "TS",
      division: "D1",
      conference: "Test Conference",
      ranking: 10,
      isFavorite: isFavorite,
      website: "test.edu",
      faviconUrl: nil,
      twitterHandle: nil,
      instagramHandle: nil,
      ncaaId: nil,
      status: status,
      statusChangedAt: "2025-01-01T00:00:00Z",
      notes: nil,
      pros: [],
      cons: [],
      offerDetails: nil,
      academicInfo: nil,
      amenities: nil,
      coachingPhilosophy: nil,
      coachingStyle: nil,
      recruitingApproach: nil,
      communicationStyle: nil,
      successMetrics: nil,
      familyUnitId: "family-1",
      createdBy: "user-1",
      updatedBy: "user-1",
      createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z"
    )
  }

  /// Personal Fit test fixture: a school with the academic-info fields the calculator reads.
  private func makeSchool(
    state: String? = nil,
    studentSize: Int? = nil,
    tuitionOOS: Double? = nil
  ) -> School {
    let info = AcademicInfo(state: state, studentSize: studentSize, tuitionOutOfState: tuitionOOS)
    return School(
      id: "school-1",
      userId: "user-1",
      name: "Test University",
      location: "Test City, TS",
      city: "Test City",
      state: state,
      division: "D1",
      conference: "Test Conference",
      ranking: 10,
      isFavorite: false,
      website: "test.edu",
      faviconUrl: nil,
      twitterHandle: nil,
      instagramHandle: nil,
      ncaaId: nil,
      status: "interested",
      statusChangedAt: "2025-01-01T00:00:00Z",
      notes: nil,
      pros: [],
      cons: [],
      offerDetails: nil,
      academicInfo: info,
      amenities: nil,
      coachingPhilosophy: nil,
      coachingStyle: nil,
      recruitingApproach: nil,
      communicationStyle: nil,
      successMetrics: nil,
      familyUnitId: "family-1",
      createdBy: "user-1",
      updatedBy: "user-1",
      createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z"
    )
  }

  private func createMockStatusHistory(
    id: String,
    previousStatus: String?,
    newStatus: String
  ) -> SchoolStatusHistory {
    let dateFormatter = ISO8601DateFormatter()
    let date = dateFormatter.date(from: "2025-01-15T10:00:00Z") ?? Date()

    return SchoolStatusHistory(
      id: id,
      schoolId: "school-1",
      previousStatus: previousStatus,
      newStatus: newStatus,
      changedBy: "user-1",
      changedAt: date,
      notes: nil,
      createdAt: date
    )
  }
}

private extension PlayerDetails {
  /// Test-only fixture for the Personal Fit signals this VM reads from the athlete profile.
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
