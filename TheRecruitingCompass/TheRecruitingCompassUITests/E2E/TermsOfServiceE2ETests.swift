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

  /// ios#770: the screen shows Terms revision 2026-12-08 and §22's website-checkout paragraph as its own text.
  @MainActor
  func testTermsScreenShowsDecember8RevisionAndWebsiteCheckoutParagraph() throws {
    screen.navigateToSignup()
    screen.selectRole(.parent)
    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 5), "Signup form should be visible")
    app.scrollViews.firstMatch.swipeUp()
    screen.termsOfServiceLink.waitAndTap()

    let lastUpdated = app.staticTexts.matching(
      NSPredicate(format: "label == %@", "Last Updated: December 8, 2026")
    ).firstMatch
    XCTAssertTrue(lastUpdated.waitForExistence(timeout: 5), "Terms should show Last Updated: December 8, 2026")

    let websiteParagraph = "If you subscribe on our website, the purchase is processed by our payment processor, "
      + "Stripe, and you are charged when you confirm the purchase. You can cancel a website subscription at any "
      + "time from the Plan page of your account."
    let website = app.staticTexts.matching(NSPredicate(format: "label == %@", websiteParagraph)).firstMatch
    XCTAssertTrue(website.waitForExistence(timeout: 5), "Terms §22 should show the website paragraph on its own")
  }
}
