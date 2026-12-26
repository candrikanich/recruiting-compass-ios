import XCTest

/// A failed delete on the interaction detail screen must say so and leave the interaction on screen (ios#870).
///
/// Launches the Debug-only `--interaction-delete-gallery`: the real detail view over a stub service whose delete always
/// fails, so no backend or sign-in is needed.
final class InteractionDeleteErrorUITests: XCTestCase {
  @MainActor
  func testFailedDeleteShowsAnAlertAndKeepsTheInteractionOnScreen() {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--interaction-delete-gallery")
    app.launch()

    let subject = app.staticTexts["interaction-subject"]
    XCTAssertTrue(subject.waitForExistence(timeout: 15))

    let menu = app.buttons["Interaction actions menu"]
    XCTAssertTrue(menu.waitForExistence(timeout: 5))
    menu.tap()
    app.buttons["Delete"].tap()
    app.sheets["Delete interaction"].buttons["Delete"].tap()

    let alert = app.alerts["Couldn't delete"]
    XCTAssertTrue(alert.waitForExistence(timeout: 5), "A failed delete must tell the user")
    XCTAssertTrue(alert.staticTexts["Couldn't delete this interaction. Try again in a moment."].exists)

    alert.buttons["OK"].tap()
    XCTAssertTrue(alert.waitForNonExistence(timeout: 3))
    XCTAssertTrue(subject.exists, "The interaction stays on screen after a failed delete")
  }
}
