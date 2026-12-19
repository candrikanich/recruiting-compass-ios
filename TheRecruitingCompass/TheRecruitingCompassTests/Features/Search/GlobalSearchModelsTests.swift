import XCTest
@testable import TheRecruitingCompass

final class GlobalSearchModelsTests: XCTestCase {
  func testSanitizedStripsFilterSyntaxAndWildcards() {
    XCTAssertEqual(SearchQuery.sanitized("  ohio, (state)*  "), "ohio state")
    XCTAssertEqual(SearchQuery.sanitized("50% \"off\" a\\b"), "50 off a b")
    XCTAssertEqual(SearchQuery.sanitized(",()%*"), "")
  }

  func testWordsSplitOnWhitespace() {
    XCTAssertEqual(SearchQuery.words("Jane   Smith\n"), ["Jane", "Smith"])
  }

  func testAnyColumnContainsBuildsOrFilter() {
    XCTAssertEqual(
      SearchQuery.anyColumnContains(["subject", "content"], term: "camp"),
      "subject.ilike.%camp%,content.ilike.%camp%")
  }

  func testHitRoutesOpenEachRecordWhereAPushTapWould() {
    XCTAssertEqual(hit(.schools).route, SidebarRoute.route(for: .schoolDetail(id: "r1")))
    XCTAssertEqual(hit(.coaches).route, SidebarRoute.route(for: .coachDetail(id: "r1")))
    XCTAssertEqual(hit(.interactions).route, SidebarRoute.route(for: .interactionDetail(id: "r1")))
    XCTAssertEqual(hit(.events).route, SidebarRoute.route(for: .eventDetail(id: "r1")))
  }

  func testScopeTypes() {
    XCTAssertEqual(SearchScope.all.types, [.schools, .coaches, .interactions, .events])
    XCTAssertEqual(SearchScope.only(.coaches).types, [.coaches])
    XCTAssertEqual(SearchScope.allCases.count, 5)
  }

  func testFailedTypeIsNotNoMatches() {
    let failed = GlobalSearchResults(hits: [.schools: []], failed: [.coaches])
    XCTAssertFalse(failed.hasNoMatches)
    XCTAssertTrue(GlobalSearchResults(hits: [.schools: [], .coaches: []]).hasNoMatches)
  }

  func testAllFailedOnlyWhenEveryRequestedTypeFailed() {
    let results = GlobalSearchResults(hits: [.schools: []], failed: [.coaches])
    XCTAssertFalse(results.allFailed(of: [.schools, .coaches]))
    XCTAssertTrue(results.allFailed(of: [.coaches]))
    XCTAssertFalse(results.allFailed(of: []))
  }

  func testSchoolRowFallsBackToCityAndState() throws {
    let row = try decode(SearchSchoolRow.self, #"{"id":"s","name":"Ohio State","location":null,"city":"Columbus","state":"OH"}"#)
    XCTAssertEqual(row.hit.subtitle, "Columbus, OH")
  }

  func testSchoolRowWithEmptyLocationFallsBackToCityAndState() throws {
    let row = try decode(SearchSchoolRow.self, #"{"id":"s","name":"Ohio State","location":"","city":"Columbus","state":"OH"}"#)
    XCTAssertEqual(row.hit.subtitle, "Columbus, OH")
  }

  func testInteractionRowWithoutSubjectUsesTypeName() throws {
    let row = try decode(SearchInteractionRow.self, #"{"id":"i","subject":null,"type":"email","occurred_at":null}"#)
    XCTAssertEqual(row.hit.title, InteractionType.email.displayName)
    XCTAssertNil(row.hit.subtitle)
  }

  func testUnknownInteractionTypeStillDecodes() throws {
    let row = try decode(SearchInteractionRow.self, #"{"id":"i","subject":"Hi","type":"carrier_pigeon","occurred_at":null}"#)
    XCTAssertEqual(row.hit.title, "Hi")
  }

  private func hit(_ type: SearchResultType) -> GlobalSearchHit {
    GlobalSearchHit(type: type, recordId: "r1", title: "t", subtitle: nil)
  }

  private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
  }
}
