import XCTest

/// The guardian consent box (ios#878), driven through the Debug-only `--guardian-claim-gallery`: the real claim
/// screen over a made-up claim, with no backend or sign-in.
final class GuardianConsentUITests: XCTestCase {
  private var app: XCUIApplication!

  private static let missing = "Please tick the box to confirm Alex Athlete's account."

  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }

  private func launch(_ scenario: String) {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--guardian-claim-gallery", scenario]
    app.launch()
    XCTAssertTrue(app.navigationBars["Confirm account"].waitForExistence(timeout: 15))
  }

  private var box: XCUIElement { app.switches["guardianConsent.toggle"] }

  private func scrollTo(_ element: XCUIElement) {
    XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(element)")
    for _ in 0..<6 where !element.isHittable { app.swipeUp() }
  }

  @MainActor
  func testSignedInGuardianMustTickBeforeConfirmingAndCanRetry() {
    launch("signedIn")
    scrollTo(box)
    XCTAssertTrue(box.label.hasPrefix("I am Alex Athlete's parent or legal guardian."), box.label)
    XCTAssertEqual(box.value as? String, "0", "Never pre-ticked")

    let confirm = app.buttons["Confirm"]
    scrollTo(confirm)
    confirm.tap()
    XCTAssertTrue(app.staticTexts[Self.missing].waitForExistence(timeout: 5))

    box.tap()
    XCTAssertEqual(box.value as? String, "1")
    XCTAssertTrue(app.staticTexts[Self.missing].waitForNonExistence(timeout: 5))

    confirm.tap()
    XCTAssertTrue(app.staticTexts["That didn't work. Try again."].waitForExistence(timeout: 5))
    XCTAssertEqual(box.value as? String, "1", "The box stays ticked after a failure")

    scrollTo(confirm)
    confirm.tap()
    XCTAssertTrue(app.staticTexts["You're connected!"].waitForExistence(timeout: 5))
    XCTAssertFalse(box.exists)
  }

  @MainActor
  func testNewGuardianSeesTheBlockAndLinksOpenOnTheirOwn() {
    launch("signedOut")

    let terms = app.buttons["Terms"]
    scrollTo(terms)
    XCTAssertTrue(app.staticTexts["What you're agreeing to"].exists)
    let privacy = app.buttons["Privacy Policy"]
    // Layout rounding can report a hair under 44.
    XCTAssertGreaterThan(terms.frame.height, 43.9)
    XCTAssertGreaterThan(privacy.frame.height, 43.9)
    XCTAssertEqual(box.value as? String, "0")

    terms.tap()
    let termsPage = app.navigationBars["Terms and Conditions"]
    XCTAssertTrue(termsPage.waitForExistence(timeout: 5))
    termsPage.buttons["Back"].tap()
    XCTAssertTrue(termsPage.waitForNonExistence(timeout: 5))

    privacy.tap()
    XCTAssertTrue(app.navigationBars["Privacy Policy"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.state, .runningForeground)
  }
}
