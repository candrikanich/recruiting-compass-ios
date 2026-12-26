import XCTest
import SwiftUI
@testable import TheRecruitingCompass

final class RoleSelectionCardTests: XCTestCase {
  func testRoleSelectionCardDisplaysParentRole() {
    let card = RoleSelectionCard(
      role: .parent,
      isSelected: false,
      action: {}
    )

    XCTAssertNotNil(card)
  }

  func testRoleSelectionCardDisplaysPlayerRole() {
    let card = RoleSelectionCard(
      role: .player,
      isSelected: false,
      action: {}
    )

    XCTAssertNotNil(card)
  }

  func testRoleSelectionCardSelectednState() {
    let card = RoleSelectionCard(
      role: .parent,
      isSelected: true,
      action: {}
    )

    XCTAssertNotNil(card)
  }

  func testUserRoleDisplayNames() {
    XCTAssertEqual(UserRole.parent.displayName, "Parent")
    XCTAssertEqual(UserRole.player.displayName, "Athlete")
  }

  func testUserRoleIcons() {
    XCTAssertNotNil(UserRole.parent.icon)
    XCTAssertNotNil(UserRole.player.icon)
  }

  func testSignupWordingMatchesWeb() {
    XCTAssertEqual(UserRole.parent.signupTitle, "I'm a parent")
    XCTAssertEqual(UserRole.parent.description, "You set things up, then invite your athlete.")
    XCTAssertEqual(UserRole.player.signupTitle, "I'm the athlete")
    XCTAssertEqual(UserRole.player.description, "You run your own list, and a parent can join you.")
  }

  func testVoiceOverReadsTheChoiceWithItsExplanation() {
    XCTAssertEqual(
      UserRole.player.signupAccessibilityLabel,
      "I'm the athlete. You run your own list, and a parent can join you."
    )
  }

  func testUserRoleRequiresFamilyCode() {
    // Both roles create their own family at signup; neither requires a family code.
    XCTAssertFalse(UserRole.parent.requiresFamilyCode)
    XCTAssertFalse(UserRole.player.requiresFamilyCode)
  }
}
