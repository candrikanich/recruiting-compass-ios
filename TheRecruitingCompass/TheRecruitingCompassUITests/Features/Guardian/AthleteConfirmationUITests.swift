import XCTest

/// A parent confirming an athlete from the dashboard prompt, driven through the Debug-only
/// `--guardian-claim-gallery parent`: the real banner and form over made-up athletes, with no backend or sign-in.
final class AthleteConfirmationUITests: XCTestCase {
  private var app: XCUIApplication!

  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }

  override func tearDown() {
    XCUIDevice.shared.appearance = .light
    super.tearDown()
  }

  private func launch(_ scenario: String, extraArguments: [String] = []) {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--guardian-claim-gallery", scenario] + extraArguments
    app.launch()
    XCTAssertTrue(app.staticTexts["Confirm your athlete's account"].waitForExistence(timeout: 15))
  }

  private var box: XCUIElement { app.switches["guardianConsent.toggle"] }

  /// Long sentences are past the 128 characters a query identifier allows.
  private func staticText(_ label: String) -> XCUIElement {
    app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  private func scrollTo(_ element: XCUIElement) {
    XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing \(element)")
    for _ in 0..<12 where !element.isHittable { app.swipeUp() }
  }

  private func tap(_ element: XCUIElement) {
    scrollTo(element)
    element.tap()
  }

  private func keep(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  @MainActor
  func testParentMustTickEachAthletesBoxBeforeConfirming() {
    launch("parent")
    let body = "Athletes under 18 need a parent or guardian's confirmation to message college coaches or publish a "
      + "recruiting profile. Confirm now."
    XCTAssertTrue(staticText(body).exists)
    let alex = app.buttons["Confirm Alex Athlete's account"]
    let sam = app.buttons["Confirm Sam Sample's account"]
    XCTAssertTrue(alex.exists && sam.exists)
    keep("banner-light")

    tap(alex)
    XCTAssertTrue(box.waitForExistence(timeout: 5))
    XCTAssertEqual(box.value as? String, "0", "Never pre-ticked")
    keep("form-light")
    tap(app.buttons["Confirm account"])
    XCTAssertTrue(
      app.staticTexts["Please tick the box to confirm Alex Athlete's account."].waitForExistence(timeout: 5))

    tap(box)
    XCTAssertEqual(box.value as? String, "1")
    tap(app.buttons["Cancel"])
    XCTAssertTrue(box.waitForNonExistence(timeout: 5))

    tap(sam)
    XCTAssertTrue(box.waitForExistence(timeout: 5))
    XCTAssertEqual(box.value as? String, "0", "Alex's tick never carries to Sam")
    tap(app.buttons["Cancel"])
    XCTAssertTrue(box.waitForNonExistence(timeout: 5))

    tap(alex)
    XCTAssertEqual(box.value as? String, "0", "Unticked again on reopening")
    tap(box)
    tap(app.buttons["Confirm account"])
    XCTAssertTrue(
      app.staticTexts["Couldn't confirm this account. Try again in a moment."].waitForExistence(timeout: 5))
    tap(app.buttons["Confirm account"])

    XCTAssertTrue(app.staticTexts["Alex Athlete's account is confirmed."].waitForExistence(timeout: 5))
    XCTAssertFalse(alex.exists)
    XCTAssertTrue(sam.exists)
    keep("success-light")
  }

  @MainActor
  func testUnverifiedParentIsAskedToVerifyAndCanResend() {
    launch("parentUnverified")
    XCTAssertTrue(
      staticText("Verify your email address to confirm Alex Athlete and Sam Sample. Check your inbox for the link.")
        .exists)
    XCTAssertFalse(app.buttons["Confirm Alex Athlete's account"].exists)
    keep("unverified-light")
    let resend = app.buttons["Resend email"]
    XCTAssertGreaterThan(resend.frame.height, 43.9)
    tap(resend)
    XCTAssertTrue(app.staticTexts["Sent!"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testDarkAndLargestTextStayReachable() {
    XCUIDevice.shared.appearance = .dark
    launch("parent")
    keep("banner-dark")
    tap(app.buttons["Confirm Alex Athlete's account"])
    XCTAssertTrue(box.waitForExistence(timeout: 5))
    keep("form-dark")

    app.terminate()
    XCUIDevice.shared.appearance = .light
    launch("parent", extraArguments: [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
    ])
    keep("banner-largest-text")
    tap(app.buttons["Confirm Alex Athlete's account"])
    scrollTo(box)
    keep("form-largest-text")
    scrollTo(app.buttons["Confirm account"])
    keep("form-largest-text-buttons")
    XCTAssertTrue(app.buttons["Confirm account"].isHittable)
  }
}
