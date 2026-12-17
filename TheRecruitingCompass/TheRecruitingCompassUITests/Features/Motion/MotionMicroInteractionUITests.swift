import XCTest

/// What a user sees and does with the four motion components, on the Debug-only `--motion-gallery` screen
/// (the real screens need a signed-in backend). Screenshots land in the xcresult.
final class MotionMicroInteractionUITests: XCTestCase {
  private func launchGallery() -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app, animated: true)
    app.launchArguments.append("--motion-gallery")
    app.launch()
    return app
  }

  private func attach(_ app: XCUIApplication, _ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  @MainActor
  func test_periodPicker_isSelectableButtons_andTappingMonthlySelectsIt() {
    let app = launchGallery()
    let yearly = app.buttons["Yearly"]
    let monthly = app.buttons["Monthly"]
    XCTAssertTrue(yearly.waitForExistence(timeout: 15))
    XCTAssertTrue(yearly.isSelected, "Yearly starts selected")
    XCTAssertFalse(monthly.isSelected)
    XCTAssertGreaterThanOrEqual(monthly.frame.height, 44, "segments keep a 44pt target")
    attach(app, "period-yearly")

    monthly.tap()

    XCTAssertTrue(app.staticTexts["monthly-selected"].waitForExistence(timeout: 5))
    XCTAssertTrue(monthly.isSelected)
    XCTAssertFalse(yearly.isSelected)
    attach(app, "period-monthly")
  }

  @MainActor
  func test_holdToConfirm_releasingEarlyDoesNothing_holdingToTheEndConfirms() {
    let app = launchGallery()
    let hold = app.buttons["gallery-hold"]
    XCTAssertTrue(hold.waitForExistence(timeout: 15))
    XCTAssertEqual(app.staticTexts["gallery-removals"].label, "removals: 0")

    hold.press(forDuration: 0.4)
    XCTAssertEqual(app.staticTexts["gallery-removals"].label, "removals: 0", "an early release must not confirm")

    hold.press(forDuration: 1.8)
    let confirmed = NSPredicate(format: "label == %@", "removals: 1")
    let result = XCTWaiter.wait(
      for: [XCTNSPredicateExpectation(predicate: confirmed, object: app.staticTexts["gallery-removals"])],
      timeout: 5
    )
    XCTAssertEqual(result, .completed, "holding past the duration confirms exactly once")
    attach(app, "hold-confirmed")
  }

  @MainActor
  func test_holdToConfirm_isExposedAsOneNamedButton() {
    let app = launchGallery()
    let hold = app.buttons["gallery-hold"]
    XCTAssertTrue(hold.waitForExistence(timeout: 15))
    XCTAssertEqual(hold.label, "Hold to delete 12 schools")
    XCTAssertGreaterThanOrEqual(hold.frame.height, 44)
  }

  @MainActor
  func test_holdInsideListRow_shortPressDoesNotFallThroughToCancel() {
    let app = launchGallery()
    let hold = app.buttons["gallery-row-hold"]
    XCTAssertTrue(hold.waitForExistence(timeout: 15))

    hold.press(forDuration: 0.5)

    XCTAssertTrue(app.buttons["gallery-row-cancel"].exists, "releasing the hold must not trigger the row's Cancel")
    XCTAssertTrue(hold.exists)
  }

  @MainActor
  func test_uploadButton_collapsesToProgress_thenShowsSuccess() {
    let app = launchGallery()
    let upload = app.buttons["gallery-upload"]
    XCTAssertTrue(upload.waitForExistence(timeout: 15))
    XCTAssertEqual(upload.label, "Upload transcript")

    upload.tap()

    let progress = NSPredicate(format: "label == %@ AND value CONTAINS %@", "Uploading", "percent")
    let sawProgress = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: progress, object: upload)], timeout: 5)
    XCTAssertEqual(sawProgress, .completed, "VoiceOver hears 'Uploading, N percent' while it fills")
    attach(app, "upload-progress")

    let done = NSPredicate(format: "label == %@", "Uploaded")
    let sawSuccess = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: done, object: upload)], timeout: 8)
    XCTAssertEqual(sawSuccess, .completed, "finishing at 100% shows the success title")
    attach(app, "upload-success")
  }

  @MainActor
  func test_skeletonReveal_handsOffToTheLoadedContent() {
    let app = launchGallery()
    XCTAssertTrue(app.staticTexts["Coaches loaded"].waitForExistence(timeout: 10),
                  "the content appears once loading ends")
    let skeleton = app.otherElements["Loading coaches"]
    let gone = NSPredicate(format: "exists == false")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: skeleton)], timeout: 5),
                   .completed, "the skeleton is gone once the sweep finishes")
    attach(app, "reveal-done")
  }
}
