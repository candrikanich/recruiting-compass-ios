import XCTest

/// The "athletic details hidden" note on the public profile editor (web#2172 parity).
///
/// Launches the Debug-only `--athletic-note-gallery`: the real note over a real `PublicProfileViewModel` and a stub
/// service, so no backend or sign-in is needed. Copy is asserted verbatim against web.
final class AthleticHiddenNoteUITests: XCTestCase {
  private static let webCopy =
    "Athletic details and social links are now hidden by default on public profiles for players under 18, " +
    "and this has been applied to this profile. To show them again, turn on “Athletic details and social " +
    "links” under Section Configuration."

  override func tearDown() {
    XCUIDevice.shared.appearance = .light
    super.tearDown()
  }

  private func launch(dismissFails: Bool = false, slow: Bool = false, dark: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--athletic-note-gallery")
    if slow { app.launchArguments.append("--athletic-note-dismiss-slow") }
    if dismissFails { app.launchArguments.append("--athletic-note-dismiss-fails") }
    XCUIDevice.shared.appearance = dark ? .dark : .light
    app.launch()
    return app
  }

  private func attachScreenshot(_ app: XCUIApplication, named name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  @MainActor
  func testNoteShowsTheWebCopyAndDismissRemovesIt() {
    let app = launch()
    let note = app.staticTexts["athletic-hidden-notice-text"]
    XCTAssertTrue(note.waitForExistence(timeout: 15), "The note should show for a hidden minor profile")
    XCTAssertEqual(note.label, Self.webCopy)
    attachScreenshot(app, named: "athletic-note-light")

    let dismiss = app.buttons["Dismiss note"]
    XCTAssertTrue(dismiss.exists)
    XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
    XCTAssertGreaterThanOrEqual(dismiss.frame.width, 44)
    dismiss.tap()
    XCTAssertTrue(note.waitForNonExistence(timeout: 5), "A successful dismiss removes the note")
  }

  @MainActor
  func testDismissButtonIsDisabledWhileTheRequestIsInFlight() {
    let app = launch(slow: true)
    let note = app.staticTexts["athletic-hidden-notice-text"]
    XCTAssertTrue(note.waitForExistence(timeout: 15))
    let dismiss = app.buttons["Dismiss note"]
    dismiss.tap()
    let disabled = NSPredicate(format: "isEnabled == false")
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: disabled, object: dismiss)], timeout: 3), .completed)
    XCTAssertTrue(note.waitForNonExistence(timeout: 10))
  }

  @MainActor
  func testFailedDismissKeepsTheNoteAndShowsTheError() {
    let app = launch(dismissFails: true)
    let note = app.staticTexts["athletic-hidden-notice-text"]
    XCTAssertTrue(note.waitForExistence(timeout: 15))
    app.buttons["Dismiss note"].tap()
    XCTAssertTrue(app.staticTexts["Couldn't dismiss this. Try again."].waitForExistence(timeout: 5))
    XCTAssertTrue(note.exists, "A failed dismiss must not look successful")
  }

  @MainActor
  func testNoteInDarkMode() {
    let app = launch(dark: true)
    XCTAssertTrue(app.staticTexts["athletic-hidden-notice-text"].waitForExistence(timeout: 15))
    attachScreenshot(app, named: "athletic-note-dark")
  }

  @MainActor
  func testFailedDismissShowsTheErrorInDarkMode() {
    let app = launch(dismissFails: true, dark: true)
    XCTAssertTrue(app.staticTexts["athletic-hidden-notice-text"].waitForExistence(timeout: 15))
    app.buttons["Dismiss note"].tap()
    XCTAssertTrue(app.staticTexts["Couldn't dismiss this. Try again."].waitForExistence(timeout: 5))
    attachScreenshot(app, named: "athletic-note-error-dark")
  }
}
