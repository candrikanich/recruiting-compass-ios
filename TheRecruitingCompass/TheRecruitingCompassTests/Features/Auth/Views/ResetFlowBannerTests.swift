import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

/// The reset screens never read account state, so they must not claim the email is (un)verified.
@MainActor
final class ResetFlowBannerTests: XCTestCase {
  nonisolated deinit {}

  func testForgotPasswordSentStepMakesNoVerificationClaim() {
    let viewModel = ForgotPasswordViewModel(authManager: MockAuthManager())
    viewModel.state = .emailSent(submittedEmail: "parent@example.com")

    let texts = renderedTexts(of: ForgotPasswordView(viewModel: viewModel))

    XCTAssertTrue(texts.contains { $0.contains("Check your email") || $0.contains("parent@example.com") },
                  "Sent step should be on screen, got \(texts)")
    XCTAssertFalse(texts.contains { $0.localizedCaseInsensitiveContains("verif") }, "Got \(texts)")
    XCTAssertTrue(texts.contains("Didn't get it? Check your spam folder."), "Got \(texts)")
  }

  func testResetPasswordSuccessStepMakesNoVerificationClaim() {
    let viewModel = ResetPasswordViewModel(authManager: MockAuthManager())
    viewModel.state = .success

    let texts = renderedTexts(of: ResetPasswordView(viewModel: viewModel))

    XCTAssertTrue(texts.contains { $0.contains("Password Reset!") }, "Success step should be on screen, got \(texts)")
    XCTAssertFalse(texts.contains { $0.localizedCaseInsensitiveContains("verif") }, "Got \(texts)")
  }

  func testResetPasswordErrorStepDoesNotAnnounceVerificationError() {
    let viewModel = ResetPasswordViewModel(authManager: MockAuthManager())
    viewModel.state = .error(message: "Link expired")

    let texts = renderedTexts(of: ResetPasswordView(viewModel: viewModel))

    XCTAssertTrue(texts.contains { $0.contains("Invalid Link") }, "Error step should be on screen, got \(texts)")
    XCTAssertTrue(texts.contains { $0.contains("Link expired") }, "Banner keeps the message, got \(texts)")
    XCTAssertFalse(texts.contains { $0.localizedCaseInsensitiveContains("verification error") }, "Got \(texts)")
  }

  func testResetPasswordErrorMessageIsReadExactlyOnce() {
    let viewModel = ResetPasswordViewModel(authManager: MockAuthManager())
    viewModel.state = .error(message: "Link expired")

    let labels = distinctAccessibilityLabels(of: ResetPasswordView(viewModel: viewModel))

    XCTAssertEqual(labels.filter { $0.contains("Link expired") }.count, 1,
                   "Only the ErrorBanner should voice the message, got \(labels)")
  }

  func testResetPasswordScreensExposeNoStatusIconElement() {
    let failing = ResetPasswordViewModel(authManager: MockAuthManager())
    failing.state = .error(message: "Link expired")
    let succeeding = ResetPasswordViewModel(authManager: MockAuthManager())
    succeeding.state = .success

    for view in [AnyView(ResetPasswordView(viewModel: failing)), AnyView(ResetPasswordView(viewModel: succeeding))] {
      let labels = distinctAccessibilityLabels(of: view)
      let iconLabels = labels.filter { ["Close", "Selected"].contains($0) }
      XCTAssertEqual(iconLabels, [], "Status icon leaked to VoiceOver, got \(labels)")
    }
  }

  func testResetStatusIconIsHiddenFromVoiceOver() {
    for outcome in [ResetStatusIcon.Outcome.success, .failure] {
      let labels = distinctAccessibilityLabels(of: ResetStatusIcon(outcome: outcome), inNavigationStack: false)

      XCTAssertEqual(labels, [], "\(outcome) icon must contribute no accessibility element, got \(labels)")
    }
  }

  // MARK: - Helpers

  /// SwiftUI only builds its accessibility tree when an assistive client is attached, which a bare unit-test
  /// process never has; switching on the same automation flag XCUITest uses makes the rendered text readable.
  private static let accessibilityEnabled: Void = {
    typealias SetEnabled = @convention(c) (Bool) -> Void
    if let handle = dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW),
       let symbol = dlsym(handle, "_AXSSetAutomationEnabled") {
      unsafeBitCast(symbol, to: SetEnabled.self)(true)
    }
  }()

  private func renderedTexts(of view: some View) -> [String] {
    _ = Self.accessibilityEnabled
    let host = UIHostingController(rootView: NavigationStack { view })
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.rootViewController = host
    window.makeKeyAndVisible()
    host.view.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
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

  /// One pass over the accessibility tree, each element visited once, so counts reflect what VoiceOver would read
  /// rather than how many ways the traversal can reach the same node.
  private func distinctAccessibilityLabels(of view: some View, inNavigationStack: Bool = true) -> [String] {
    _ = Self.accessibilityEnabled
    let host = UIHostingController(rootView: inNavigationStack ? AnyView(NavigationStack { view }) : AnyView(view))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.rootViewController = host
    window.makeKeyAndVisible()
    host.view.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    var seen = Set<ObjectIdentifier>()
    var labels: [String] = []
    visit(host.view, seen: &seen, labels: &labels)
    window.isHidden = true
    return labels
  }

  private func visit(_ node: Any, seen: inout Set<ObjectIdentifier>, labels: inout [String]) {
    guard let object = node as? NSObject, seen.insert(ObjectIdentifier(object)).inserted else { return }
    if let label = object.accessibilityLabel, !label.isEmpty { labels.append(label) }
    let count = object.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      for index in 0..<count {
        if let child = object.accessibilityElement(at: index) { visit(child, seen: &seen, labels: &labels) }
      }
    }
    object.accessibilityElements?.forEach { visit($0, seen: &seen, labels: &labels) }
    (object as? UIView)?.subviews.forEach { visit($0, seen: &seen, labels: &labels) }
  }
}
