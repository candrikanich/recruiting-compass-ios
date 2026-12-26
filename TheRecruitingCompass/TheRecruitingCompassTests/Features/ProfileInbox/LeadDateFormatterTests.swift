import XCTest
@testable import TheRecruitingCompass

final class LeadDateFormatterTests: XCTestCase {
  private let now = ISO8601DateFormatter().date(from: "2026-12-20T12:00:00Z")!

  private func text(_ createdAt: String) -> String? { LeadDateFormatter.text(for: createdAt, now: now) }

  func test_underADay_isToday() {
    XCTAssertEqual(text("2026-12-20T09:00:00Z"), "Today")
    XCTAssertEqual(text("2026-12-19T12:00:01Z"), "Today")
  }

  func test_aFutureTimestamp_isToday() {
    XCTAssertEqual(text("2026-12-21T12:00:00Z"), "Today")
  }

  func test_oneToSixDays_isNdAgo() {
    XCTAssertEqual(text("2026-12-19T12:00:00Z"), "1d ago")
    XCTAssertEqual(text("2026-12-14T12:00:01Z"), "5d ago")
    XCTAssertEqual(text("2026-12-14T12:00:00Z"), "6d ago")
  }

  func test_aWeekOrMore_isMonthAndDay() {
    XCTAssertEqual(text("2026-12-13T12:00:00Z"), "Dec 13")
    XCTAssertEqual(text("2026-11-02T12:00:00Z"), "Nov 2")
  }

  func test_postgresMicrosecondTimestamps_parse() {
    XCTAssertEqual(text("2026-12-18T11:59:00.123456+00:00"), "2d ago")
    XCTAssertEqual(text("2026-12-18T11:59:00+00:00"), "2d ago")
  }

  func test_anUnreadableTimestamp_hasNoDate() {
    XCTAssertNil(text("not a date"))
  }
}
