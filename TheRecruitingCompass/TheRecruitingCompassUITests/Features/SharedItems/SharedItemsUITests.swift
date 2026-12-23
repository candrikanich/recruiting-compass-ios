import XCTest

/// The shared items list and the sign-out warning, driven through the Debug-only `--shared-items-gallery`: the real
/// views over a temporary folder with three items and stand-ins for saving, so no share extension, backend or sign-in.
final class SharedItemsUITests: XCTestCase {
  private var app: XCUIApplication!

  private func launch(_ extraArguments: String...) {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--shared-items-gallery")
    app.launchArguments.append(contentsOf: extraArguments)
    app.launch()
    XCTAssertTrue(app.staticTexts["Signed in"].waitForExistence(timeout: 15))
  }

  private var warning: XCUIElement { app.alerts["3 shared items will be deleted"] }

  @MainActor
  func testSignOutWarnsWhileItemsWaitAndCancelKeepsThem() {
    launch()

    app.buttons["gallery-sign-out"].tap()
    XCTAssertTrue(warning.waitForExistence(timeout: 5), "Signing out must warn before deleting shared items")
    warning.buttons["Cancel"].tap()

    XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Signed in"].exists)
    XCTAssertTrue(app.buttons["Discard Fall highlights"].exists, "Cancel keeps the items")
  }

  @MainActor
  func testConfirmingTheWarningSignsOutAndDeletesTheItems() {
    launch()

    app.buttons["gallery-sign-out"].tap()
    XCTAssertTrue(warning.waitForExistence(timeout: 5))
    warning.buttons["Sign out"].tap()

    XCTAssertTrue(app.staticTexts["Signed out"].waitForExistence(timeout: 5))
    app.buttons["Sign in"].tap()
    XCTAssertTrue(app.staticTexts["Signed in"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Nothing to review"].waitForExistence(timeout: 5), "The items are gone for good")
  }

  @MainActor
  func testSignOutDoesNotWarnWhenNothingIsWaiting() {
    launch("--shared-items-empty")

    app.buttons["gallery-sign-out"].tap()

    XCTAssertTrue(app.staticTexts["Signed out"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.alerts.firstMatch.exists)
  }

  /// The app only rereads when it comes forward, and in Split View it never left.
  @MainActor
  func testSignOutWarnsAboutAnItemSharedWhileTheAppStayedOpen() {
    launch("--shared-items-arriving")
    app.buttons["Share from another app"].tap()

    app.buttons["gallery-sign-out"].tap()

    XCTAssertTrue(
      app.alerts["1 shared item will be deleted"].waitForExistence(timeout: 5), "An item the app hasn't listed yet still counts")
    XCTAssertTrue(app.staticTexts["Signed in"].exists)
  }

  @MainActor
  func testDiscardIsLargeEnoughAndAsksBeforeDeleting() {
    launch()

    let discard = app.buttons["Discard Fall highlights"]
    XCTAssertTrue(discard.waitForExistence(timeout: 5))
    XCTAssertGreaterThanOrEqual(discard.frame.height, 44)
    discard.tap()
    app.buttons["Discard"].firstMatch.tap()

    XCTAssertTrue(discard.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Discard Transcript"].exists)
  }

  // MARK: Reviewing

  @MainActor
  func testSavedVideoLeavesTheListAndTheFormStaysOpenMeanwhile() {
    launch("--shared-items-slow-save")

    let review = app.buttons["Review Fall highlights"]
    XCTAssertTrue(review.waitForExistence(timeout: 5))
    XCTAssertGreaterThanOrEqual(review.frame.height, 44)
    review.tap()
    let form = app.navigationBars["Add video link"]
    XCTAssertTrue(form.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Athlete, Maya Lee"].exists, "The form says whose profile it goes on")
    form.buttons["Save"].tap()

    dragToClose(form)
    XCTAssertFalse(form.waitForNonExistence(timeout: 2), "Closing mid-save would leave the item to be saved twice")

    XCTAssertTrue(form.waitForNonExistence(timeout: 20))
    XCTAssertTrue(app.buttons["Review Transcript"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Discard Fall highlights"].exists, "A saved item leaves the list")
  }

  @MainActor
  func testUploadedPDFLeavesTheListAndCannotBeCancelledMeanwhile() {
    launch("--shared-items-slow-save")
    let form = openTranscript()
    XCTAssertTrue(app.staticTexts["Athlete, Maya Lee"].exists, "The form says whose documents it goes to")
    app.buttons["Document type, Document type"].tap()
    app.buttons["Transcript"].firstMatch.tap()
    form.buttons["Upload"].tap()

    XCTAssertFalse(form.buttons["Cancel"].isEnabled, "Cancelling doesn't stop the upload")
    dragToClose(form)
    XCTAssertFalse(form.waitForNonExistence(timeout: 2), "Closing mid-upload would leave the item to be saved twice")

    XCTAssertTrue(form.waitForNonExistence(timeout: 20))
    XCTAssertTrue(app.buttons["Review Fall highlights"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Discard Transcript"].exists, "An uploaded item leaves the list")
  }

  @MainActor
  func testCancellingAReviewKeepsTheItem() {
    launch()
    let form = openTranscript()

    form.buttons["Cancel"].tap()

    XCTAssertTrue(form.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Review Transcript"].exists)
  }

  /// The whole height of the screen: a swipe over the bar alone is too short to close any sheet.
  @MainActor
  private func dragToClose(_ form: XCUIElement) {
    form.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
      forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)),
      withVelocity: .fast, thenHoldForDuration: 0)
  }

  @MainActor
  private func openTranscript() -> XCUIElement {
    let review = app.buttons["Review Transcript"]
    XCTAssertTrue(review.waitForExistence(timeout: 5))
    review.tap()
    let form = app.navigationBars["Upload document"]
    XCTAssertTrue(form.waitForExistence(timeout: 5))
    return form
  }
}
