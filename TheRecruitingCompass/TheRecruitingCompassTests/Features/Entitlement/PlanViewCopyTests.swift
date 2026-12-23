import XCTest
@testable import TheRecruitingCompass

/// Plan billing is per player: plans cover one or two players (web#2209, web `pages/settings/plan.vue`). Web shows
/// the support-email line to parents only; everyone else sees the first sentence.
final class PlanViewCopyTests: XCTestCase {
  func testParentFooterMatchesWebPlanWording() {
    XCTAssertEqual(
      PlanView.footerCopy(for: .parent),
      "Your plan covers one or two athletes. For three or more athletes, email support@therecruitingcompass.com."
    )
  }

  func testNonParentFooterIsOnlyTheCoverageSentence() {
    for role in [UserRole.player, nil] {
      XCTAssertEqual(PlanView.footerCopy(for: role), "Your plan covers one or two athletes.")
    }
  }

  func testFooterDropsSiblingAndFamilyWording() {
    let denied = [
      "sibling", "whole family", "every parent and athlete", "one athlete's family", "gets their own family"
    ]
    for role in [UserRole.parent, .player, nil] {
      for old in denied {
        XCTAssertNil(PlanView.footerCopy(for: role).range(of: old, options: .caseInsensitive), old)
      }
    }
  }
}
