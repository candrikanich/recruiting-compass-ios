import XCTest
@testable import TheRecruitingCompass

final class InviteDetailsMessageTests: XCTestCase {
  private func message(role: String, inviterName: String? = nil) -> String {
    InviteDetails(
      invitationId: "1", email: "invitee@example.com", role: role, familyName: "Test Family", inviterName: inviterName
    ).invitationMessage
  }

  func testPlayerInviteSaysAthlete() {
    XCTAssertEqual(message(role: "player"), "You've been invited to join as an athlete.")
  }

  func testPlayerInviteWithInviterSaysAthlete() {
    XCTAssertEqual(message(role: "player", inviterName: "Sam"), "Sam invited you as an athlete.")
  }

  func testParentInviteSaysParent() {
    XCTAssertEqual(message(role: "parent"), "You've been invited to join as a parent.")
  }

  func testParentInviteWithInviterSaysParent() {
    XCTAssertEqual(message(role: "parent", inviterName: "Sam"), "Sam invited you as a parent.")
  }

  func testUnknownRoleIsNotShown() {
    XCTAssertEqual(message(role: "coach"), "You've been invited to join.")
  }

  func testUnknownRoleWithInviterIsNotShown() {
    XCTAssertEqual(message(role: "coach", inviterName: "Sam"), "Sam invited you to join.")
  }
}
