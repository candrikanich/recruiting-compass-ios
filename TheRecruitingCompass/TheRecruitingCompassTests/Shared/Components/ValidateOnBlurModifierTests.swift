import SwiftUI
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ValidateOnBlurModifierTests: XCTestCase {
  nonisolated deinit {}

  func testLeavingAFilledFieldValidates() {
    XCTAssertTrue(ValidateOnBlurModifier.shouldValidate(text: "abc", hasError: false))
  }

  func testPassingThroughAnEmptyFieldIsQuiet() {
    XCTAssertFalse(ValidateOnBlurModifier.shouldValidate(text: "", hasError: false))
  }

  func testAnEmptiedFieldThatShowsAnErrorIsRechecked() {
    XCTAssertTrue(ValidateOnBlurModifier.shouldValidate(text: "", hasError: true))
  }

  /// Showing or hiding a password swaps the field underneath, dropping focus while someone is still typing.
  func testShowingAndHidingThePasswordRunsNoCheck() async throws {
    let form = PasswordForm()
    let window = try host(PasswordHarness(form: form))
    defer { window.isHidden = true }

    for visible in [true, false] {
      try await focus(in: window)
      form.isVisible = visible
      try await settle()

      XCTAssertEqual(form.blurCount, 0, "Checked the field when the password was \(visible ? "shown" : "hidden")")
    }
  }

  func testLeavingThePasswordFieldRunsTheCheck_shownOrHidden() async throws {
    let form = PasswordForm()
    let window = try host(PasswordHarness(form: form))
    defer { window.isHidden = true }

    for (count, visible) in [(1, false), (2, true)] {
      form.isVisible = visible
      try await settle()
      let field = try await focus(in: window)
      field.resignFirstResponder()
      try await settle()

      XCTAssertEqual(form.blurCount, count, "password \(visible ? "shown" : "hidden")")
    }
  }

  private func host(_ view: some View) throws -> UIWindow {
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    window.layoutIfNeeded()
    return window
  }

  private func settle() async throws {
    try await Task.sleep(for: .seconds(0.4))
  }

  @discardableResult
  private func focus(in window: UIWindow) async throws -> UITextField {
    try await settle()
    let field = try XCTUnwrap(textField(in: window))
    XCTAssertTrue(field.becomeFirstResponder())
    try await settle()
    return field
  }

  private func textField(in view: UIView) -> UITextField? {
    (view as? UITextField) ?? view.subviews.lazy.compactMap { self.textField(in: $0) }.first
  }
}

@Observable
@MainActor
private final class PasswordForm {
  nonisolated deinit {}
  var isVisible = false
  var blurCount = 0
}

private struct PasswordHarness: View {
  @Bindable var form: PasswordForm

  var body: some View {
    PasswordFormField(
      label: "Password", placeholder: "Password", text: .constant("abc"), error: .constant(nil),
      isPasswordVisible: $form.isVisible, onBlur: { form.blurCount += 1 }
    )
    .padding()
  }
}
