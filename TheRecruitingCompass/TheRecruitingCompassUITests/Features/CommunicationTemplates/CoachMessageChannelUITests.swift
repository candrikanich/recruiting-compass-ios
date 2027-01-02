import XCTest

/// ios#1120: a Text button opens a text and an Email button opens an email, from every place that has both. Runs on
/// the Debug-only `--period-note-gallery` screens: the real card, coach page and follow-up list, no backend.
final class CoachMessageChannelUITests: XCTestCase {
  private func launch(_ scenario: String) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    // Nothing here needs a backend, and none may be reached.
    app.launchEnvironment["SUPABASE_URL"] = "http://127.0.0.1:9"
    app.launchArguments += ["--period-note-gallery", scenario]
    app.launch()
    return app
  }

  /// Taps the button, then "Write my own", and checks which way "Send as" starts.
  @discardableResult
  private func assertStarts(
    on channel: String, scenario: String, tapping label: String,
    file: StaticString = #filePath, line: UInt = #line
  ) -> XCUIApplication {
    let app = launch(scenario)
    let button = app.buttons[label].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 150), "no \(label) button", file: file, line: line)
    // The coach page says it couldn't load the history.
    let alert = app.alerts.firstMatch
    if scenario == "coach-detail", alert.waitForExistence(timeout: 20) {
      alert.buttons.firstMatch.tap()
    }
    button.tap()
    let writeOwn = app.buttons["messageGoalOwn"]
    XCTAssertTrue(writeOwn.waitForExistence(timeout: 60), "no message sheet", file: file, line: line)
    writeOwn.tap()
    let picker = app.segmentedControls.firstMatch
    XCTAssertTrue(picker.waitForExistence(timeout: 10), "no Send as", file: file, line: line)
    XCTAssertTrue(picker.buttons[channel].isSelected, "\(label) should start on \(channel)", file: file, line: line)
    return app
  }

  @MainActor
  func test_coachCard_textStartsOnText_andTheAthleteCanSwitch() {
    let app = assertStarts(on: "Text", scenario: "coach-card", tapping: "Text coach")
    let picker = app.segmentedControls.firstMatch
    picker.buttons["Email"].tap()
    XCTAssertTrue(picker.buttons["Email"].isSelected)
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5), "an email has a subject")
  }

  @MainActor
  func test_coachCard_emailStartsOnEmail() {
    assertStarts(on: "Email", scenario: "coach-card", tapping: "Email coach")
  }

  @MainActor
  func test_coachPage_textStartsOnText() {
    assertStarts(on: "Text", scenario: "coach-detail", tapping: "Text")
  }

  @MainActor
  func test_followUpList_textStartsOnText() {
    assertStarts(on: "Text", scenario: "coach-followup", tapping: "Text Jordan Example")
  }

  @MainActor
  func test_coachPage_emailStartsOnEmail() {
    assertStarts(on: "Email", scenario: "coach-detail", tapping: "Email")
  }

  @MainActor
  func test_followUpList_emailStartsOnEmail() {
    assertStarts(on: "Email", scenario: "coach-followup", tapping: "Email Jordan Example")
  }
}
