import XCTest
@testable import TheRecruitingCompass

/// Kept apart from SchoolsListViewModelTests, which is past SwiftLint's file-length limit.
@MainActor
final class SchoolsListViewModelFavoriteRaceTests: XCTestCase {
  private var sut: SchoolsListViewModel!
  private var mockService: MockSchoolsService!

  override func setUp() async throws {
    mockService = MockSchoolsService()
    let authManager = MockAuthManager()
    sut = SchoolsListViewModel(
      schoolsService: mockService,
      familyManager: FamilyManager(familyService: MockFamilyService(), authManager: authManager),
      preferenceService: MockPreferenceManager(),
      authManager: authManager,
      interactionsService: MockInteractionsService(),
      eventsService: MockEventsService(),
      coachesService: MockCoachesService(),
      offersService: MockOffersService(),
      cache: InMemoryCache()
    )
  }

  override func tearDown() async throws {
    sut = nil
    mockService = nil
  }

  func testToggleFavorite_secondTapWhileSavingIsIgnored() async {
    let school = School.mock(id: "school-1", name: "Stanford University").with(isFavorite: false)
    sut.allSchools = [school]
    let gate = AsyncGate()
    mockService.toggleFavoriteGate = { await gate.wait() }

    let save = Task { await sut.toggleFavorite(school: school) }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "the save never started")
    await sut.toggleFavorite(school: sut.allSchools[0])

    XCTAssertEqual(mockService.toggleFavoriteCallCount, 1)
    XCTAssertTrue(sut.allSchools[0].isFavorite)
    gate.open()
    await save.value
  }
}
