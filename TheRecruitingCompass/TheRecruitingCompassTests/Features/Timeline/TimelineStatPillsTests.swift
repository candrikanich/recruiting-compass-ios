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

  func testStatusCardText_drawsTheCaptionForEveryLabel() {
    let expected: [(StatusLabel, String)] = [
      (.gettingStarted, "Getting started"), (.onTrack, "On track"),
      (.slightlyBehind, "Slightly behind"), (.atRisk, "At risk")
    ]
    for (label, text) in expected {
      let card = pills(status: .init(score: 40, label: label)).cardText(for: .status)
      XCTAssertEqual(card.value, "40/100")
      XCTAssertEqual(card.caption, text)
      XCTAssertTrue(card.accessibility.contains(text))
    }
  }

  func testStatusCardText_noCaptionForUnknownOrMissingLabel() {
    for status in [TimelineStatPills.Status(score: 40, label: .unknown), .init(score: 40, label: nil)] {
      let card = pills(status: status).cardText(for: .status)
      XCTAssertNil(card.caption)
      XCTAssertEqual(card.value, "40/100")
    }
  }

  func testOtherCards_haveNoCaption() {
    let view = pills(status: .init(score: 40, label: .atRisk))
    XCTAssertNil(view.cardText(for: .tasks).caption)
    XCTAssertEqual(view.cardText(for: .tasks).value, "1/2")
    XCTAssertNil(view.cardText(for: .milestones).caption)
    XCTAssertEqual(view.cardText(for: .milestones).value, "1/4")
  }
}
