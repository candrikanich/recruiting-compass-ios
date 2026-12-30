import SwiftUI
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class InviteConsentNoticeTests: XCTestCase {
  nonisolated deinit {}

  private let wording = "If this athlete is under 18, sending the invite means you're their parent or legal guardian, "
    + "you consent to their use of The Recruiting Compass, and you agree to the Terms and Privacy Policy on their behalf."

  func testWording_matchesTheWebInviteForm() {
    XCTAssertEqual(String(InviteConsentNotice.wording.characters), wording)
  }

  func testLinks_openTheirOwnDocument() throws {
    let links = InviteConsentNotice.wording.runs.compactMap { run in
      run.link.map { (String(InviteConsentNotice.wording[run.range].characters), InviteConsentNotice.document(for: $0)) }
    }
    XCTAssertEqual(links.map(\.0), ["Terms", "Privacy Policy"])
    XCTAssertEqual(links.map(\.1), [.termsOfService, .privacyPolicy])
    XCTAssertNil(InviteConsentNotice.document(for: try XCTUnwrap(URL(string: "https://example.com"))))
  }

  func testInviteAthleteSheet_showsTheWordingBeforeSend() async throws {
    let viewModel = ParentOnboardingWizardViewModel(
      familyService: MockFamilyService(), authManager: parent(), onboardingService: MockOnboardingService())

    try await assertWordingComesBeforeSend(in: InviteAthleteView(viewModel: viewModel))
  }

  func testInviteAthleteSheet_keepsTheWordingAfterAnError() async throws {
    let service = MockFamilyService()
    service.shouldSucceed = false
    let viewModel = ParentOnboardingWizardViewModel(
      familyService: service, authManager: parent(), onboardingService: MockOnboardingService())
    viewModel.inviteEmail = "athlete@example.com"
    await viewModel.sendInvite()
    XCTAssertNotNil(viewModel.errorMessage)

    try await assertWordingComesBeforeSend(in: InviteAthleteView(viewModel: viewModel))
  }

  func testFamilyManagement_showsTheWordingOnlyForAnAthlete() async throws {
    let viewModel = FamilyManagementViewModel(
      familyService: MockFamilyService(), authManager: parent(), inboundDraftsService: MockInboundDraftsAPIService())

    viewModel.inviteRole = .player
    try await assertWordingComesBeforeSend(in: FamilyManagementParentView(viewModel: viewModel))

    viewModel.inviteRole = .parent
    let shown = await labels(in: FamilyManagementParentView(viewModel: viewModel))
    XCTAssertTrue(shown.contains("Send invite"), "Got \(shown)")
    XCTAssertFalse(shown.contains { $0.hasPrefix("If this athlete") }, "Got \(shown)")
  }

  func testIsInvitingAthlete_matchesTheRoleThatIsSent() async {
    let auth = parent()
    let service = MockFamilyService()
    let viewModel = FamilyManagementViewModel(
      familyService: service, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService())

    for (role, isAthlete) in [(FamilyManagementViewModel.InviteRole.player, true), (.parent, false)] {
      viewModel.inviteRole = role
      XCTAssertEqual(viewModel.isInvitingAthlete, isAthlete)
      viewModel.inviteEmail = "family@example.com"
      await viewModel.sendEmailInvite()
      XCTAssertEqual(service.lastInviteRole, role.rawValue)
    }

    viewModel.inviteRole = .player
    auth.setMockUser(User(
      id: "athlete-1", email: "athlete@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player))
    XCTAssertFalse(viewModel.isInvitingAthlete)
  }

  // MARK: - Helpers

  private func parent() -> MockAuthManager {
    let auth = MockAuthManager()
    auth.setMockUser(User(
      id: "parent-1", email: "parent@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent))
    return auth
  }

  private func assertWordingComesBeforeSend(
    in view: some View, file: StaticString = #filePath, line: UInt = #line
  ) async throws {
    let shown = await labels(in: view)
    let notice = try XCTUnwrap(shown.firstIndex(of: wording), "Got \(shown)", file: file, line: line)
    let send = try XCTUnwrap(shown.firstIndex(of: "Send invite"), "Got \(shown)", file: file, line: line)
    XCTAssertLessThan(notice, send, file: file, line: line)
  }

  /// Accessibility labels in the order VoiceOver reads them, once the Send button is on screen.
  private func labels(in view: some View) async -> [String] {
    AccessibilityAutomation.require()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 2400))
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    let deadline = ContinuousClock.now + .seconds(10)
    var found: [String] = []
    repeat {
      try? await Task.sleep(for: .milliseconds(50))
      found = []
      if let root = window.rootViewController?.view { collect(root, into: &found) }
    } while !found.contains("Send invite") && ContinuousClock.now < deadline
    return found
  }

  private func collect(_ node: NSObject, into labels: inout [String]) {
    if let label = node.accessibilityLabel { labels.append(label) }
    let count = node.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      for index in 0..<count {
        if let child = node.accessibilityElement(at: index) as? NSObject { collect(child, into: &labels) }
      }
    } else if let view = node as? UIView {
      view.subviews.forEach { collect($0, into: &labels) }
    }
  }
}
