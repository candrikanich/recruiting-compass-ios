import XCTest
@testable import TheRecruitingCompass

/// The same cases as web's `eventTypes.spec.ts`.
final class EventStatusTests: XCTestCase {
  nonisolated deinit {}

  func test_upcomingEventNobodySignedUpFor_isBeingConsidered() {
    for type in ["camp", "showcase", "tournament"] {
      XCTAssertEqual(FullEvent.mock(type: type, startDate: "2027-02-10").status(today: "2027-02-10"), .considering)
    }
  }

  func test_afterTheLastDay_itIsNotRegistered() {
    XCTAssertEqual(
      FullEvent.mock(type: "camp", startDate: "2027-02-10").status(today: "2027-02-11"), .notRegistered)
  }

  func test_gamesVisitsAndUnknownTypes_areNeverConsidered() {
    for type in ["game", "official_visit", "combine"] {
      XCTAssertEqual(FullEvent.mock(type: type, startDate: "2027-02-10").status(today: "2027-01-01"), .notRegistered)
    }
  }

  func test_attended_winsOverTheDate() {
    XCTAssertEqual(FullEvent.mock(startDate: "2027-02-10", attended: true).status(today: "2027-01-01"), .attended)
  }
}
