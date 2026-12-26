import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

/// What a guardian sees when the claim link opens (ios#456): the sheet starts on create-account, because only that
/// path signs up with `skipVerificationEmail: true` and so joins the player's family.
@MainActor
final class GuardianClaimViewTests: XCTestCase {
  nonisolated deinit {}

  private let details = GuardianClaimDetails(
    guardianEmail: "guardian@example.com", playerName: "Alex Player",
    playerDateOfBirth: "2011-01-01", playerGraduationYear: 2029, expiresAt: "2026-12-31T00:00:00Z")

  private func makeViewModel(creatingAccount: Bool) -> GuardianClaimViewModel {
    let service = MockGuardianService()
    service.mockClaimDetails = details
    let viewModel = GuardianClaimViewModel(
      token: "t", guardianService: service, authManager: MockAuthManager(),
      turnstileTokenProvider: MockTurnstileTokenProvider())
    viewModel.state = .loaded(details)
    if !creatingAccount { viewModel.isCreatingAccount = false }
    return viewModel
  }

  func testSheetOpensOnTheCreateAccountForm() {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: makeViewModel(creatingAccount: true)))

    for expected in ["First name", "Last name", "Confirm password", "Create account & confirm"] {
      XCTAssertTrue(texts.contains(expected), "Missing \(expected), got \(texts)")
    }
    XCTAssertFalse(texts.contains("Sign in & confirm"), "Sign-in form must not be the default, got \(texts)")
  }

  func testSignInFormShowsWhenGuardianSwitchesToIt() {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: makeViewModel(creatingAccount: false)))

    XCTAssertTrue(texts.contains("Sign in & confirm"), "Got \(texts)")
    XCTAssertFalse(texts.contains("Create account & confirm"), "Got \(texts)")
    XCTAssertFalse(texts.contains("First name"), "Got \(texts)")
  }

  // MARK: - Helpers

  private func renderedTexts(of view: some View) -> [String] {
    AccessibilityAutomation.require()
    let host = UIHostingController(rootView: view)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.rootViewController = host
    window.makeKeyAndVisible()
    host.view.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    var texts: [String] = []
    collect(host.view, into: &texts)
    window.isHidden = true
    return texts
  }

  private func collect(_ node: Any, into texts: inout [String]) {
    guard let object = node as? NSObject else { return }
    if let label = object.accessibilityLabel, !label.isEmpty { texts.append(label) }
    let count = object.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      for index in 0..<count {
        if let child = object.accessibilityElement(at: index) { collect(child, into: &texts) }
      }
    }
    object.accessibilityElements?.forEach { collect($0, into: &texts) }
    (object as? UIView)?.subviews.forEach { collect($0, into: &texts) }
  }
}
