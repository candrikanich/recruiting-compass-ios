import XCTest

/// What a family sees when their plan is read-only (ios#669), driven through the Debug-only `--read-only-gallery`: the
/// real banner, notice and forms over a made-up plan, so no backend or sign-in is needed.
final class ReadOnlyPlanUITests: XCTestCase {
  private var app: XCUIApplication!
  private let parentMessage = "Your plan is read-only right now. Choose a plan to add or change anything."
  private let playerMessage = "Your plan is read-only right now. A parent can choose a plan for your family."

  private func launch(_ extraArguments: String...) {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--read-only-gallery")
    app.launchArguments.append(contentsOf: extraArguments)
    app.launch()
    XCTAssertTrue(app.buttons["Add a school"].waitForExistence(timeout: 15))
  }

  private func capture(_ name: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  @MainActor
  func testParent_bannerStays_andAnOpeningFormSaysWhyThenCloses() {
    launch()
    XCTAssertTrue(app.staticTexts[parentMessage].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["read-only-banner-see-plan"].exists)
    capture("banner-parent")

    app.buttons["Add a school"].tap()
    let notice = app.alerts["Read-only plan"]
    XCTAssertTrue(notice.waitForExistence(timeout: 10))
    XCTAssertTrue(notice.staticTexts[parentMessage].exists)
    XCTAssertTrue(notice.buttons["See your plan"].exists)
    capture("notice-parent")
    notice.buttons["Close"].tap()

    XCTAssertTrue(app.buttons["Add a school"].waitForExistence(timeout: 5), "the form closes with the notice")
    XCTAssertFalse(app.navigationBars["Add school"].exists)
    XCTAssertTrue(app.staticTexts[parentMessage].exists, "the banner stays")
  }

  @MainActor
  func testPlayer_isAskedToAskAParent_andNeverOfferedAPlan() {
    launch("--read-only-as-player")
    XCTAssertTrue(app.staticTexts[playerMessage].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["read-only-banner-see-plan"].exists)
    capture("banner-player")

    app.buttons["Video links"].tap()
    XCTAssertTrue(app.staticTexts["Fall film"].waitForExistence(timeout: 5))
    app.buttons["Add video link"].tap()
    let notice = app.alerts["Read-only plan"]
    XCTAssertTrue(notice.waitForExistence(timeout: 5))
    XCTAssertTrue(notice.staticTexts[playerMessage].exists)
    XCTAssertFalse(notice.buttons["See your plan"].exists)
    capture("notice-player")
    notice.buttons["Close"].tap()
    XCTAssertTrue(app.staticTexts["Fall film"].exists, "a screen that isn't only a form stays open")
    XCTAssertFalse(app.textFields["URL, Video URL field"].exists)
  }

  @MainActor
  func testPlanPaidForElsewhere_closesTheNoticeAndLeavesTheFormReady() {
    launch("--read-only-renewed")
    XCTAssertTrue(app.staticTexts[parentMessage].waitForExistence(timeout: 5))
    app.buttons["Add a school"].tap()
    XCTAssertTrue(app.navigationBars["Add school"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.alerts["Read-only plan"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(app.navigationBars["Add school"].exists)
    capture("renewed-form")
  }

  /// The save is refused while the form is open: the reason has to show over the form, which keeps what was typed.
  @MainActor
  func testPlanEndsWithAFormOpen_explainsOverTheFormAndKeepsTheTyping() {
    launch("--read-only-ends-later")
    XCTAssertFalse(app.staticTexts[parentMessage].exists)
    app.buttons["Video links"].tap()
    XCTAssertTrue(app.staticTexts["Fall film"].waitForExistence(timeout: 5))
    app.buttons["Add video link"].tap()

    let url = app.textFields["URL, Video URL field"]
    XCTAssertTrue(url.waitForExistence(timeout: 5))
    url.tap()
    url.typeText("https://hudl.com/new")
    app.buttons["Save"].tap()

    let error = app.alerts["Error"]
    XCTAssertTrue(error.waitForExistence(timeout: 5))
    XCTAssertTrue(error.staticTexts[parentMessage].exists)
    capture("refused-in-sheet")
    error.buttons.firstMatch.tap()
    XCTAssertEqual(url.value as? String, "https://hudl.com/new")
  }
}
