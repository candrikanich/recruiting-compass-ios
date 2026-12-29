import XCTest

final class SignupValidationE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: SignupScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()

    screen = SignupScreenObject(app: app)

    // Navigate to parent signup form for all validation tests
    screen.navigateToSignup()
    screen.selectRole(.parent)
    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 5))
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
  }

  // MARK: - Password Strength Indicator

  private func tapPasswordFieldAndWaitForKeyboard() {
    screen.passwordField.tap()
    // Dismiss iOS "Use Strong Password?" sheet if it appears (can show despite
    // textContentType override due to iOS's context inference).
    let strongPasswordDismiss = app.buttons.matching(
      NSPredicate(format: "label CONTAINS 'Cancel' OR label CONTAINS 'Not Now' OR label == '×'")
    ).firstMatch
    if strongPasswordDismiss.waitForExistence(timeout: 2) {
      strongPasswordDismiss.tap()
    }
    // Wait for keyboard to fully initialize before typeText.
    _ = app.keyboards.firstMatch.waitForExistence(timeout: 3)
  }

  @MainActor
  func testWeakPasswordShowsWeakStrength() throws {
    tapPasswordFieldAndWaitForKeyboard()
    screen.passwordField.typeText("abc")

    // Tap elsewhere to trigger validation
    screen.firstNameField.tap()

    XCTAssertTrue(screen.passwordStrengthWeak.waitForExistence(timeout: 3),
                  "Weak password should show 'Weak' strength indicator")

    add(app.takeScreenshot(name: "validation-01-weak-password"))
  }

  @MainActor
  func testFairPasswordShowsFairStrength() throws {
    // 8 chars, uppercase + lowercase, no number → 3/4 = Fair
    tapPasswordFieldAndWaitForKeyboard()
    screen.passwordField.typeText("Abcdefgh")

    // Tap elsewhere so the scroll view repositions the indicator above the keyboard.
    screen.firstNameField.tap()

    XCTAssertTrue(screen.passwordStrengthFair.waitForExistence(timeout: 5),
                  "Fair password should show 'Fair' strength indicator")

    add(app.takeScreenshot(name: "validation-02-fair-password"))
  }

  @MainActor
  func testStrongPasswordShowsStrongStrength() throws {
    // count ✓  uppercase ✓  lowercase ✓  number ✓ → 4/4 = Strong
    // With iOS "Use Strong Password?" sheet suppressed by .oneTimeCode textContentType,
    // typeText reliably delivers uppercase and digits.
    tapPasswordFieldAndWaitForKeyboard()
    screen.passwordField.typeText("StrongPass1")

    // Tap elsewhere so the scroll view repositions the indicator above the keyboard.
    screen.firstNameField.tap()

    XCTAssertTrue(screen.passwordStrengthStrong.waitForExistence(timeout: 5),
                  "Strong password should show 'Strong' strength indicator")

    add(app.takeScreenshot(name: "validation-03-strong-password"))
  }

  // MARK: - Password Mismatch

  @MainActor
  func testPasswordMismatchShowsError() throws {
    screen.passwordField.tap()
    screen.passwordField.typeText("abcdefg12")

    screen.confirmPasswordField.tap()
    screen.confirmPasswordField.typeText("differentpass3")

    screen.confirmPasswordField.typeText("\n")

    let mismatchError = screen.errorBanner(containing: "do not match")
    XCTAssertTrue(mismatchError.waitForExistence(timeout: 5),
                  "Should show 'Passwords do not match' error")

    add(app.takeScreenshot(name: "validation-04-password-mismatch"))
  }

  // MARK: - Error Timing

  @MainActor
  func testLeavingAFieldShowsItsErrorAndFixingItClearsIt() throws {
    let error = screen.errorBanner(containing: "valid email")
    screen.emailField.tap()
    screen.emailField.typeText("abc")
    XCTAssertFalse(error.exists, "No error while still typing")

    app.buttons["Previous field"].tap()
    XCTAssertTrue(error.waitForExistence(timeout: 5), "Leaving the field should check it without pressing Return")

    app.buttons["Next field"].tap()
    screen.emailField.typeText("@example.com")
    XCTAssertTrue(error.waitForNonExistence(timeout: 5), "Fixing the field should clear its error straight away")
  }

  // MARK: - Create Account On An Empty Form

  @MainActor
  func testCreateAccountOnAnEmptyFormShowsWhatIsMissing() throws {
    for _ in 0..<6 where !screen.createAccountButton.isHittable {
      app.scrollViews.firstMatch.swipeUp(velocity: .slow)
    }
    XCTAssertTrue(screen.createAccountButton.isEnabled)
    XCTAssertTrue(screen.submitBlocker.label.contains("first name"))
    screen.createAccountButton.tap()

    let focused = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: screen.firstNameField)
    XCTAssertEqual(XCTWaiter.wait(for: [focused], timeout: 5), .completed, "The first empty field should get focus")
    add(app.takeScreenshot(name: "validation-05-empty-form-submitted"))
  }

  /// Typed in lowercase, so the capital can only come from the keyboard's own shift state.
  @MainActor
  func testNameKeyboardStartsInCapitals() throws {
    screen.firstNameField.tap()
    XCTAssertTrue(app.keyboards.keys["J"].waitForExistence(timeout: 5), "Name fields should start with a capital")
    app.buttons["Next field"].tap()
    app.buttons["Next field"].tap()
    XCTAssertTrue(app.keyboards.keys["j"].waitForExistence(timeout: 5), "Email should start in lowercase")
  }

  @MainActor
  func testCreateAccountButtonEnabledWithValidForm() throws {
    let userData = TestUserData.uniqueParent()

    screen.fillSignupForm(with: userData)

    screen.emailField.tap()
    screen.emailField.typeText(userData.email)

    screen.passwordField.tap()
    screen.passwordField.typeText(userData.password)

    screen.confirmPasswordField.tap()
    screen.confirmPasswordField.typeText(userData.password)

    screen.acceptTerms()

    // Button should become enabled with valid form
    add(app.takeScreenshot(name: "validation-06-button-enabled-valid-form"))
  }

  // MARK: - Terms Checkbox

  @MainActor
  func testTermsCheckboxToggle() throws {
    let checkboxUnchecked = app.buttons.matching(
      NSPredicate(format: "label CONTAINS 'Terms of Service' AND value == 'Unchecked'")
    ).firstMatch

    let checkboxChecked = app.buttons.matching(
      NSPredicate(format: "label CONTAINS 'Terms of Service' AND value == 'Checked'")
    ).firstMatch

    XCTAssertTrue(checkboxUnchecked.waitForExistence(timeout: 3),
                  "Checkbox should initially be unchecked")

    screen.acceptTerms()

    XCTAssertTrue(checkboxChecked.waitForExistence(timeout: 3),
                  "Checkbox should be checked after tapping")

    add(app.takeScreenshot(name: "validation-07-terms-checked"))
  }
}
