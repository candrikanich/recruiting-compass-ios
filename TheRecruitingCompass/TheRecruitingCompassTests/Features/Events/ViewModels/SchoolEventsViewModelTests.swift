import XCTest
@testable import TheRecruitingCompass

private final class MockSchoolEventsService: SchoolEventsManaging, @unchecked Sendable {
  var own: [FullEvent] = []
  var listed: [ListedSchoolEvent] = []
  var error: Error?

  func fetchOwnEvents(schoolId: String) async throws -> [FullEvent] { own }
  func fetchListedEvents(schoolId: String) async throws -> [ListedSchoolEvent] {
    if let error { throw error }
    return listed
  }
}

@MainActor
final class SchoolEventsViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let service = MockSchoolEventsService()
  private lazy var sut = SchoolEventsViewModel(schoolId: "s1", service: service, today: { "2027-01-15" })

  func test_upcomingFirst_thenPast_newestFirst() async {
    service.own = [
      .mock(id: "old", startDate: "2026-05-01"), .mock(id: "later", startDate: "2027-06-01"),
      .mock(id: "recent", startDate: "2026-11-01")
    ]
    service.listed = [.init(attendance: "unknown", event: .mock(id: "today", startDate: "2027-01-15"))]
    await sut.load()
    XCTAssertEqual(sut.items?.map(\.id), ["today", "later", "recent", "old"])
  }

  func test_linkedBothWays_showsOnce_withWhatIsKnown() async throws {
    service.own = [.mock(id: "a", startDate: "2027-02-01")]
    service.listed = [
      .init(attendance: "confirmed", event: .mock(id: "a", startDate: "2027-02-01")),
      .init(attendance: "expected", event: .mock(id: "b", startDate: "2027-02-02")),
      .init(attendance: "unknown", event: .mock(id: "c", startDate: "2027-02-03")),
      .init(attendance: "confirmed", event: nil)
    ]
    await sut.load()
    let items = try XCTUnwrap(sut.items)
    XCTAssertEqual(items.map(\.id), ["a", "b", "c"])
    XCTAssertEqual(items[0].attendanceNote?.contains("confirmed"), true)
    XCTAssertEqual(items[1].attendanceNote?.contains("not confirmed"), true)
    XCTAssertNil(items[2].attendanceNote)
  }

  func test_failedLoad_isNotAnEmptyList() async {
    service.error = URLError(.notConnectedToInternet)
    await sut.load()
    XCTAssertTrue(sut.loadFailed)
    XCTAssertNil(sut.items)
    service.error = nil
    await sut.load()
    XCTAssertFalse(sut.loadFailed)
    XCTAssertEqual(sut.items?.count, 0)
  }
}
