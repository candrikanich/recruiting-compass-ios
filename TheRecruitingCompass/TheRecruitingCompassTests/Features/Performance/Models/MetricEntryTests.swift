import XCTest
@testable import TheRecruitingCompass

/// The same rules as web `utils/metrics/entry.ts`.
@MainActor
final class MetricEntryTests: XCTestCase {
  nonisolated deinit {}

  private func entry(_ typed: String, _ type: String) -> MetricEntry? {
    let type = MetricType(rawValue: type)
    return MetricEntry(typed, type: type, unit: type.defaultUnit)
  }

  func test_reads_whatTheAthleteTyped() {
    for (typed, type, value, text) in [
      ("92.1", "velocity", 92.1, "92.1 mph"), (" 92.1 MPH ", "exit_velo", 92.1, "92.1 mph"), (".312", "batting_avg", 0.312, ".312"),
      ("1:52.4", "event_time", 112.4, "1:52.4"), ("52.41", "free_100", 52.41, "52.41"), ("52.41 sec", "event_time", 52.41, "52.41"),
      ("1:02:03", "race_time", 3723, "1:02:03"), ("6.9", "sixty_time", 6.9, "6.9 sec")
    ] {
      let result = entry(typed, type)
      XCTAssertEqual(result?.value, value, typed)
      XCTAssertEqual(result?.displayText(unit: MetricType(rawValue: type).defaultUnit), text, typed)
    }
  }

  func test_refuses_whatItCannotRead() {
    for (typed, type) in [
      ("fast", "velocity"), ("", "velocity"), ("1:52.4", "velocity"), ("1:75", "event_time"), ("1e5", "velocity"), ("nan", "velocity")
    ] {
      XCTAssertNil(entry(typed, type), typed)
    }
  }

  func test_percent_hasNoSpace() {
    XCTAssertEqual(MetricEntry("35", type: .other, unit: "%")?.displayText(unit: "%"), "35%")
  }
}
