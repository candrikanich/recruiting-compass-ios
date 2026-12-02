import XCTest
@testable import TheRecruitingCompass

final class TimelineStatPillsTests: XCTestCase {
  nonisolated deinit {}

  private func pills(status: TimelineStatPills.Status?) -> TimelineStatPills {
    TimelineStatPills(
      status: status, taskCompleted: 1, taskTotal: 2, milestonesCompleted: 1, milestonesTotal: 4
    )
  }

  func testNoStatus_hidesTheStatusCard() {
    XCTAssertEqual(pills(status: nil).visibleCards, [.tasks, .milestones])
  }

  func testStatus_showsTheStatusCardFirst() {
    XCTAssertEqual(pills(status: .init(score: 50, label: .onTrack)).visibleCards, [.status, .tasks, .milestones])
  }

  func testStatusText_everyLabelReadsSentenceCase() {
    let expected: [(StatusLabel, String)] = [
      (.gettingStarted, "Getting started"),
      (.onTrack, "On track"),
      (.slightlyBehind, "Slightly behind"),
      (.atRisk, "At risk")
    ]
    for (label, text) in expected {
      XCTAssertEqual(label.displayText, text)
      XCTAssertEqual(pills(status: .init(score: 50, label: label)).statusText, text)
    }
  }

  func testStatusText_unknownLabelShowsNoText() {
    XCTAssertNil(StatusLabel.unknown.displayText)
    XCTAssertNil(pills(status: .init(score: 50, label: .unknown)).statusText)
  }

  func testStatusText_missingLabelOrStatusShowsNoText() {
    XCTAssertNil(pills(status: .init(score: 50, label: nil)).statusText)
    XCTAssertNil(pills(status: nil).statusText)
  }

  func testStatusAccessibility_includesLabelTextWhenPresent() {
    XCTAssertTrue(pills(status: .init(score: 72, label: .onTrack)).statusAccessibility.contains("On track"))
    XCTAssertFalse(pills(status: .init(score: 72, label: .unknown)).statusAccessibility.contains("unknown"))
  }

  func testStatusText_neverLeaksRawEnumValue() {
    for label in [StatusLabel.gettingStarted, .onTrack, .slightlyBehind, .atRisk] {
      XCTAssertFalse(label.displayText?.contains("_") ?? false)
    }
  }
}
