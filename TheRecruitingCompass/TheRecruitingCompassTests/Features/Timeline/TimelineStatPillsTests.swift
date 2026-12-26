import XCTest
@testable import TheRecruitingCompass

final class TimelineStatPillsTests: XCTestCase {
  nonisolated deinit {}

  func testCards_showTasksThenMilestones() {
    XCTAssertEqual(TimelineStatPills.Card.allCases, [.tasks, .milestones])
  }

  func testCardText_printsAndSpeaksTheCounts() {
    let view = TimelineStatPills(taskCompleted: 1, taskTotal: 2, milestonesCompleted: 1, milestonesTotal: 4)
    XCTAssertEqual(view.cardText(for: .tasks).value, "1/2")
    XCTAssertEqual(view.cardText(for: .tasks).accessibility, "Tasks 1 of 2 complete, 50 percent")
    XCTAssertEqual(view.cardText(for: .milestones).value, "1/4")
    XCTAssertEqual(view.cardText(for: .milestones).accessibility, "Milestones 1 of 4 complete")
  }
}
