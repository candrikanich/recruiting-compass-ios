import XCTest

final class TermsOfServiceE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: SignupScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()

    screen = SignupScreenObject(app: app)
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
  }

  // MARK: - Terms of Service Sheet

  @MainActor
  func testOpenTermsOfServiceFromSignupAndDismiss() throws {
    screen.navigateToSignup()
    screen.selectRole(.parent)
    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 5), "Signup form should be visible")

    // Scroll down to reveal the terms link (it may be below the fold in the signup form)
    app.scrollViews.firstMatch.swipeUp()
    screen.termsOfServiceLink.waitAndTap()

    let termsContent = app.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS 'Last Updated'")
    ).firstMatch
    XCTAssertTrue(termsContent.waitForExistence(timeout: 5), "Terms and Conditions screen should show content (Last Updated)")

    let backButton = app.buttons["Back"]
    XCTAssertTrue(backButton.waitForExistence(timeout: 2), "Back button should be visible")
    backButton.tap()

    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 3), "Should return to signup form after dismissing Terms")
  }

  /// ios#770: the screen shows Terms revision 2026-12-14 and the Apple-only §22(f), and never mentions Stripe.
  @MainActor
  func testTermsScreenShowsDecember14RevisionAndAppleOnlyRefunds() throws {
    screen.navigateToSignup()
    screen.selectRole(.parent)
    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 5), "Signup form should be visible")
    app.scrollViews.firstMatch.swipeUp()
    screen.termsOfServiceLink.waitAndTap()

    let lastUpdated = app.staticTexts.matching(
      NSPredicate(format: "label == %@", "Last Updated: December 14, 2026")
    ).firstMatch
    XCTAssertTrue(lastUpdated.waitForExistence(timeout: 5), "Terms should show Last Updated: December 14, 2026")

    let refunds = "(f) Refunds. Refunds for App Store purchases are governed by Apple's policies, and you request "
      + "them from Apple. We do not give prorated refunds for a partial billing period unless the law requires "
      + "one. Cancelling stops your next renewal; it does not refund a period you have already paid for."
    let refundsText = app.staticTexts.matching(NSPredicate(format: "label == %@", refunds)).firstMatch
    XCTAssertTrue(refundsText.waitForExistence(timeout: 5), "Terms §22(f) should show the Apple-only refunds text")

    let stripe = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'stripe'"))
    XCTAssertEqual(stripe.count, 0, "Terms should never mention Stripe")
  }
}
