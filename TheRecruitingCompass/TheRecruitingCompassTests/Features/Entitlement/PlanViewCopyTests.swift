import XCTest
@testable import TheRecruitingCompass

/// Plan billing is per player (web#1510): one player per plan, siblings are billed separately.
final class PlanViewCopyTests: XCTestCase {
  func testFooterDescribesPerPlayerPlan() {
    XCTAssertEqual(
      PlanView.footerCopy,
      "Your plan covers one player's family. Each sibling gets their own family."
    )
  }

  func testFooterDropsOriginalAndFirstRoundWording() {
    let denied = [
      "whole family", "every parent and athlete", "additional sibling", "sibling's family", "sibling player"
    ]
    for old in denied {
      XCTAssertNil(PlanView.footerCopy.range(of: old, options: .caseInsensitive), old)
    }
  }
}

final class PlanViewTrialLineTests: XCTestCase {
  private let message = "Your free trial ends Sunday, September 6."

  func testParentSeesDateAndWebsSecondSentence() {
    XCTAssertEqual(
      PlanView.trialEndsText(message: message, role: .parent, hasError: false),
      "Your free trial ends Sunday, September 6. After that, you can still see everything you've added, "
        + "but editing pauses until you choose a plan."
    )
  }

  func testHiddenForAthleteAndMissingRole() {
    XCTAssertNil(PlanView.trialEndsText(message: message, role: .player, hasError: false))
    XCTAssertNil(PlanView.trialEndsText(message: message, role: nil, hasError: false))
  }

  func testHiddenWhenPlanFailedToLoad() {
    XCTAssertNil(PlanView.trialEndsText(message: message, role: .parent, hasError: true))
  }

  func testHiddenWithoutMessage() {
    XCTAssertNil(PlanView.trialEndsText(message: nil, role: .parent, hasError: false))
  }
}
