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

  // MARK: - Consent block (ios#878)

  private static let statement = "I am Alex Player's parent or legal guardian. I consent to their use of "
    + "The Recruiting Compass, and I agree to the Terms and Privacy Policy for myself and on their behalf."
  private static let consentTexts = [
    "What you're agreeing to", "Once you confirm, Alex Player can:", "message college coaches",
    "publish a recruiting profile that anyone with the link can view", "Read the", "Terms", "Privacy Policy",
    statement
  ]
  private static let oldLabel = "I agree to the Terms of Service and Privacy Policy"

  private func signedInViewModel(email: String = "guardian@example.com") -> GuardianClaimViewModel {
    let auth = MockAuthManager()
    auth.isAuthenticated = true
    auth.user = User(
      id: "g1", email: email, emailConfirmedAt: nil, fullName: "Guardian",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent, dateOfBirth: nil)
    let service = MockGuardianService()
    service.mockClaimDetails = details
    let viewModel = GuardianClaimViewModel(
      token: "t", guardianService: service, authManager: auth,
      turnstileTokenProvider: MockTurnstileTokenProvider(), announcer: MockAccessibilityAnnouncer())
    viewModel.state = .loaded(details)
    return viewModel
  }

  private func assertShowsConsentBlock(
    _ viewModel: GuardianClaimViewModel, _ path: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: viewModel))
    for expected in Self.consentTexts {
      XCTAssertTrue(texts.contains(expected), "\(path) is missing \(expected), got \(texts)", file: file, line: line)
    }
    XCTAssertFalse(texts.contains(Self.oldLabel), "\(path) still shows the old checkbox", file: file, line: line)
  }

  func testConsentBlockShowsWhenAlreadySignedIn() {
    assertShowsConsentBlock(signedInViewModel(), "Signed in")
  }

  func testConsentBlockShowsOnTheSignInForm() {
    assertShowsConsentBlock(makeViewModel(creatingAccount: false), "Sign in")
  }

  func testConsentBlockShowsOnTheCreateAccountForm() {
    assertShowsConsentBlock(makeViewModel(creatingAccount: true), "Create account")
  }

  func testNoConsentBlockForTheWrongAccount() {
    let texts = renderedTexts(of: GuardianClaimView(viewModel: signedInViewModel(email: "other@example.com")))

    XCTAssertFalse(texts.contains(Self.statement), "Got \(texts)")
  }

  func testNoConsentBlockForAnUnusableLink() {
    let service = MockGuardianService()
    service.shouldThrowResolveClaimError = true
    let viewModel = GuardianClaimViewModel(
      token: "t", guardianService: service, authManager: MockAuthManager(),
      turnstileTokenProvider: MockTurnstileTokenProvider())

    let texts = renderedTexts(of: GuardianClaimView(viewModel: viewModel))

    XCTAssertFalse(texts.contains("What you're agreeing to"), "Got \(texts)")
  }

  func testMissingConsentErrorIsShown() async {
    let viewModel = signedInViewModel()
    await viewModel.confirm()

    let texts = renderedTexts(of: GuardianClaimView(viewModel: viewModel))

    XCTAssertTrue(texts.contains("Please tick the box to confirm Alex Player's account."), "Got \(texts)")
  }

  func testSignupCheckboxWordingIsUnchanged() {
    let texts = renderedTexts(of: TermsCheckbox(
      isChecked: .constant(false), onTermsPressed: {}, onPrivacyPressed: {}))

    XCTAssertTrue(texts.contains(Self.oldLabel), "Got \(texts)")
  }

  // MARK: - Helpers

  private func renderedTexts(of view: some View) -> [String] {
    AccessibilityAutomation.require()
    let host = UIHostingController(rootView: view)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 2400))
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
