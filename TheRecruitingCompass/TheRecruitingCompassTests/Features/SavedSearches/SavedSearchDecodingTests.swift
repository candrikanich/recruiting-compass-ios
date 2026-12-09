import XCTest
@testable import TheRecruitingCompass

final class SavedSearchDecodingTests: XCTestCase {
  nonisolated deinit {}

  /// A row exactly as PostgREST returns it from web-written data.
  private func row(
    searchType: String = "schools",
    filters: String = #"{"v": 1, "schools": {"division": "D1", "state": "OH", "verified": true}, "coaches": {}}"#
  ) -> Data {
    Data("""
    {"id": "11111111-1111-1111-1111-111111111111", "user_id": "u-1", "family_unit_id": "f-1",
     "name": "Ohio D1", "description": "Camps to visit", "query": "state", "search_type": "\(searchType)",
     "filters": \(filters), "is_favorite": true, "use_count": 3,
     "last_used_at": "2026-12-08T10:15:30.123456+00:00", "created_at": "2026-12-07T21:00:00+00:00",
     "updated_at": "2026-12-08T10:15:30.123456+00:00"}
    """.utf8)
  }

  private func decode(_ data: Data) throws -> SavedSearch {
    try JSONDecoder().decode(SavedSearch.self, from: data)
  }

  func testDecodesWebWrittenRow() throws {
    let search = try decode(row())

    XCTAssertEqual(search.id, "11111111-1111-1111-1111-111111111111")
    XCTAssertEqual(search.userId, "u-1")
    XCTAssertEqual(search.familyUnitId, "f-1")
    XCTAssertEqual(search.name, "Ohio D1")
    XCTAssertEqual(search.description, "Camps to visit")
    XCTAssertEqual(search.query, "state")
    XCTAssertEqual(search.searchType, .schools)
    XCTAssertEqual(search.filters.schools, SavedSearchFilters.Schools(division: "D1", state: "OH", verified: true))
    XCTAssertNotNil(search.filters.coaches)
    XCTAssertTrue(search.isFavorite)
    XCTAssertEqual(search.useCount, 3)
    XCTAssertEqual(search.lastUsedAt, "2026-12-08T10:15:30.123456+00:00")
    XCTAssertEqual(search.createdAt, "2026-12-07T21:00:00+00:00")
  }

  func testDecodesRowWithNullDescriptionAndLastUsedAt() throws {
    let data = Data("""
    {"id": "a", "user_id": "u", "family_unit_id": "f", "name": "n", "description": null, "query": "",
     "search_type": "all", "filters": {}, "is_favorite": false, "use_count": 0, "last_used_at": null,
     "created_at": "2026-12-07T21:00:00+00:00", "updated_at": "2026-12-07T21:00:00+00:00"}
    """.utf8)

    let search = try decode(data)

    XCTAssertNil(search.description)
    XCTAssertNil(search.lastUsedAt)
    XCTAssertEqual(search.filters, SavedSearchFilters())
  }

  func testUnknownFilterKeysAndNewerVersionAreIgnored() throws {
    let filters = """
    {"v": 7, "schools": {"division": "D2", "mascot": "owl", "verified": null},
     "interactions": {"sentiment": "positive"}, "metrics": {"minValue": 0}, "future": [1, 2, 3]}
    """

    let search = try decode(row(filters: filters))

    XCTAssertEqual(search.filters.schools, SavedSearchFilters.Schools(division: "D2", state: nil, verified: nil))
    XCTAssertNil(search.filters.coaches)
  }

  func testWrongTypedFilterFieldDropsThatFieldNotTheRow() throws {
    let filters = #"{"v": "one", "schools": {"division": 1, "state": "OH", "verified": "yes"}, "coaches": "x"}"#

    let search = try decode(row(filters: filters))

    XCTAssertEqual(search.filters.schools, SavedSearchFilters.Schools(division: nil, state: "OH", verified: nil))
    XCTAssertNil(search.filters.coaches)
    XCTAssertEqual(search.name, "Ohio D1")
  }

  func testMalformedSchoolsGroupDoesNotDiscardTheCoachesGroup() throws {
    let search = try decode(row(filters: #"{"v": 1, "schools": 5, "coaches": {}}"#))

    XCTAssertNil(search.filters.schools)
    XCTAssertNotNil(search.filters.coaches)
  }

  func testWebEmptyStringFiltersDecodeAsNoChoice() throws {
    let search = try decode(row(filters: #"{"v": 1, "schools": {"division": "", "state": "", "verified": null}}"#))

    XCTAssertEqual(search.filters.schools, SavedSearchFilters.Schools())
  }

  func testNonObjectFiltersDoNotFailTheRow() throws {
    let search = try decode(row(filters: "[]"))

    XCTAssertEqual(search.filters, SavedSearchFilters())
  }

  func testUnsupportedSearchTypesDecodeButAreHiddenOnIOS() throws {
    let interactions = try decode(row(searchType: "interactions"))
    let metrics = try decode(row(searchType: "metrics"))
    let future = try decode(row(searchType: "offers"))

    XCTAssertEqual(interactions.searchType, .interactions)
    XCTAssertEqual(metrics.searchType, .metrics)
    XCTAssertEqual(future.searchType, .unknown("offers"))
    XCTAssertEqual([interactions, metrics, future].visibleOnIOS, [])
  }

  func testSupportedSearchTypesAreVisibleOnIOS() throws {
    let all = try ["all", "schools", "coaches"].map { try decode(row(searchType: $0)) }

    XCTAssertEqual(all.visibleOnIOS.count, 3)
    XCTAssertEqual(all.map(\.searchType), [.all, .schools, .coaches])
  }

  func testEncodesFiltersInWebShape() throws {
    let filters = SavedSearchFilters(
      schools: .init(division: "D1", state: nil, verified: nil), coaches: .init()
    )

    let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(filters)) as? [String: Any]
    let schools = json?["schools"] as? [String: Any]

    XCTAssertEqual(json?["v"] as? Int, 1)
    XCTAssertEqual(schools?["division"] as? String, "D1")
    XCTAssertEqual(schools?["state"] as? String, "")
    XCTAssertTrue(schools?["verified"] is NSNull)
    XCTAssertEqual((json?["coaches"] as? [String: Any])?.count, 0)
    XCTAssertNil(json?["interactions"])
  }

  func testSearchTypeEncodesAsRawColumnValue() throws {
    let encoded = try JSONEncoder().encode([SavedSearchType.coaches, .unknown("offers")])

    XCTAssertEqual(String(data: encoded, encoding: .utf8), #"["coaches","offers"]"#)
  }
}
