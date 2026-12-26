import XCTest
@testable import TheRecruitingCompass

final class SavedSearchFilterMappingTests: XCTestCase {
  nonisolated deinit {}

  private func saved(
    query: String = "", type: SavedSearchType = .schools, filters: SavedSearchFilters = SavedSearchFilters()
  ) -> SavedSearch {
    SavedSearch(id: "s", userId: "u", familyUnitId: "f", name: "n", query: query, searchType: type, filters: filters)
  }

  func testSchoolFiltersSaveTheirTextDivisionAndStateInWebsShape() {
    var filters = SchoolFilters()
    filters.searchText = "tech"
    filters.division = .d2
    filters.state = "OH"

    XCTAssertEqual(filters.savedSearchFilters, SavedSearchFilters(schools: .init(division: "D2", state: "OH")))
  }

  func testRestoringASchoolsSearchSetsTextDivisionAndStateAndClearsTheRest() {
    var current = SchoolFilters()
    current.status = .contacted
    current.isFavoritesOnly = true
    current.maxDistance = 50
    current.sortBy = .personalFit
    let search = saved(query: "tech", filters: SavedSearchFilters(schools: .init(division: "D2", state: "OH")))

    let restored = current.restoring(search)

    XCTAssertEqual(restored.searchText, "tech")
    XCTAssertEqual(restored.division, .d2)
    XCTAssertEqual(restored.state, "OH")
    XCTAssertNil(restored.status)
    XCTAssertFalse(restored.isFavoritesOnly)
    XCTAssertNil(restored.maxDistance)
    XCTAssertEqual(restored.sortBy, .personalFit, "sort order is a view preference, not part of a search")
  }

  func testRestoringIgnoresADivisionThisBuildDoesNotKnow() {
    let search = saved(filters: SavedSearchFilters(schools: .init(division: "D9", state: "OH")))
    let restored = SchoolFilters().restoring(search)
    XCTAssertNil(restored.division)
    XCTAssertEqual(restored.state, "OH")
  }

  func testRestoringACrossEntitySearchWithNoSchoolsGroupOnlySetsTheText() {
    var current = SchoolFilters()
    current.division = .d1
    current.state = "OH"
    let restored = current.restoring(saved(query: "mia", type: .all))
    XCTAssertEqual(restored.searchText, "mia")
    XCTAssertNil(restored.division)
    XCTAssertNil(restored.state, "no state saved means no state filter, never an empty one that hides every school")
  }

  func testRestoringASearchWithADivisionButNoStateLeavesTheStateUnset() {
    var current = SchoolFilters()
    current.state = "OH"
    let search = saved(query: "duke", filters: SavedSearchFilters(schools: .init(division: "D1", state: nil)))

    let restored = current.restoring(search)

    XCTAssertEqual(restored.division, .d1)
    XCTAssertNil(restored.state, "an unset state must not filter the list down to schools with a blank state")
  }

  func testSchoolsSaveEligibility() {
    var filters = SchoolFilters()
    XCTAssertFalse(filters.canSaveSearch)
    filters.searchText = "   "
    XCTAssertFalse(filters.canSaveSearch)
    filters.searchText = "oh"
    XCTAssertTrue(filters.canSaveSearch)
    filters.searchText = ""
    filters.state = "OH"
    XCTAssertTrue(filters.canSaveSearch)
    filters.state = nil
    filters.division = .d3
    XCTAssertTrue(filters.canSaveSearch)
  }

  func testFiltersTheListCannotSaveDoNotOfferSave() {
    var filters = SchoolFilters()
    filters.status = .contacted
    filters.isFavoritesOnly = true
    XCTAssertFalse(filters.canSaveSearch, "saving would store an empty search")
  }

  func testCoachFiltersSaveTheTextWithAnEmptyCoachesGroup() {
    var filters = CoachFilters()
    filters.searchText = "smith"
    XCTAssertEqual(filters.savedSearchFilters, SavedSearchFilters(coaches: .init()))
    XCTAssertTrue(filters.canSaveSearch)
    XCTAssertFalse(CoachFilters().canSaveSearch)
  }

  func testRestoringACoachSearchSetsTheTextAndClearsTheOtherFilters() {
    var current = CoachFilters()
    current.role = .head
    current.lastContactDays = 30
    current.schoolId = "school-1"
    current.sortBy = .school

    let restored = current.restoring(saved(query: "smith", type: .coaches))

    XCTAssertEqual(restored.searchText, "smith")
    XCTAssertNil(restored.role)
    XCTAssertNil(restored.lastContactDays)
    XCTAssertNil(restored.schoolId)
    XCTAssertEqual(restored.sortBy, .school, "sort order is a view preference, not part of a search")
  }
}
