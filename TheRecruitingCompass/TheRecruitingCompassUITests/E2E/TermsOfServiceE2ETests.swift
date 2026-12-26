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
      NSPredicate(format: "label CONTAINS 'Last updated'")
    ).firstMatch
    XCTAssertTrue(termsContent.waitForExistence(timeout: 5), "Terms and Conditions screen should show content (Last updated)")

    let backButton = app.buttons["Back"]
    XCTAssertTrue(backButton.waitForExistence(timeout: 2), "Back button should be visible")
    backButton.tap()

    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 3), "Should return to signup form after dismissing Terms")
  }

  /// ios#770 / ios#811 / web#2268: the screen shows Terms revision 2026-12-23, the Apple-only §22(f), the plan prices and
  /// the iOS-app terms, and never mentions Stripe.
  @MainActor
  func testTermsScreenShowsDecember23RevisionAppleOnlyRefundsAndPlanPrices() throws {
    screen.navigateToSignup()
    screen.selectRole(.parent)
    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 5), "Signup form should be visible")
    app.scrollViews.firstMatch.swipeUp()
    screen.termsOfServiceLink.waitAndTap()

    let lastUpdated = app.staticTexts.matching(
      NSPredicate(format: "label == %@", "Last updated: December 23, 2026")
    ).firstMatch
    XCTAssertTrue(lastUpdated.waitForExistence(timeout: 5), "Terms should show Last updated: December 23, 2026")

    let refunds = "(f) Refunds. Refunds for App Store purchases are governed by Apple's policies, and you request "
      + "them from Apple. We do not give prorated refunds for a partial billing period unless the law requires "
      + "one. Cancelling stops your next renewal; it does not refund a period you have already paid for."
    let refundsText = app.staticTexts.matching(NSPredicate(format: "label == %@", refunds)).firstMatch
    XCTAssertTrue(refundsText.waitForExistence(timeout: 5), "Terms §22(f) should show the Apple-only refunds text")

    let preamble = "Please also review our Privacy Policy, which is incorporated by reference into these Terms."
    XCTAssertTrue(
      app.staticTexts[preamble].waitForExistence(timeout: 5), "Terms should open with the Privacy Policy preamble")

    let priceSentences = "One athlete costs $99/year or $12.99/month. Two athletes cost $147.99/year or $19.49/month."
    let prices = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", priceSentences)).firstMatch
    XCTAssertTrue(prices.waitForExistence(timeout: 5), "Terms §22(c) should state the two plan prices")

    let iosTerms = app.staticTexts["23. Additional Terms for the iOS App"]
    XCTAssertTrue(iosTerms.waitForExistence(timeout: 5), "Terms should end with the iOS app terms and contact at §24")
    XCTAssertTrue(app.staticTexts["24. Contact Information"].waitForExistence(timeout: 5))

    let unpublish = "Your public athlete profile is hidden while your subscription is inactive and returns when "
      + "you renew. You can unpublish it at any time."
    let readOnlyClause = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", unpublish)).firstMatch
    XCTAssertTrue(readOnlyClause.waitForExistence(timeout: 5), "Terms §22(g) should say the profile is hidden while lapsed")

    let stripe = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'stripe'"))
    XCTAssertEqual(stripe.count, 0, "Terms should never mention Stripe")
  }

  /// web#2268: §17 says every non-transactional email has an unsubscribe link, never that some lack one.
  @MainActor
  func testTermsSection17SaysEachNonTransactionalEmailHasUnsubscribeLink() throws {
    screen.navigateToSignup()
    screen.selectRole(.parent)
    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 5), "Signup form should be visible")
    app.scrollViews.firstMatch.swipeUp()
    screen.termsOfServiceLink.waitAndTap()

    let sentence = "Each non-transactional email has an unsubscribe link."
    let section17 = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", sentence)).firstMatch
    XCTAssertTrue(section17.waitForExistence(timeout: 5), "Terms §17 should say each non-transactional email has an unsubscribe link")
    let stale = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "have no unsubscribe link"))
    XCTAssertEqual(stale.count, 0, "Terms should not say any email lacks an unsubscribe link")
  }
}
