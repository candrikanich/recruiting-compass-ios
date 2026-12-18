import XCTest
@testable import TheRecruitingCompass

@MainActor
final class FamilyManagementViewModelResendTests: XCTestCase {
  nonisolated deinit {}

  func testResendInvitation_serverMessageIsShown_andPendingInvitationStays() async {
    let service = MockFamilyService()
    service.shouldSucceed = false
    service.mockError = FamilyError.serverError("Email sending is paused right now. Try again later.")
    let sut = FamilyManagementViewModel(
      familyService: service,
      authManager: MockAuthManager(),
      inboundDraftsService: MockInboundDraftsAPIService()
    )
    let invitation = FamilyInvitation(
      id: "i1", familyUnitId: "family-A", invitedBy: nil, invitedEmail: "gran@example.com", role: "parent",
      token: nil, status: "pending", expiresAt: nil, createdAt: nil, acceptedAt: nil, declinedAt: nil
    )
    sut.pendingInvitations = [invitation]

    await sut.resendInvitation(invitation)

    XCTAssertEqual(sut.errorMessage, "Email sending is paused right now. Try again later.")
    XCTAssertEqual(sut.pendingInvitations.map(\.id), ["i1"])
    XCTAssertEqual(service.lastResendId, "i1")
  }
}
