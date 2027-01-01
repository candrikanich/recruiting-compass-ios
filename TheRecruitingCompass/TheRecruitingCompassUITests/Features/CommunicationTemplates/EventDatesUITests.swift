import XCTest

/// A message about a saved event writes a date the check before sending reads back correctly (ios#1055).
///
/// Launches the Debug-only `--event-dates-gallery`: the real event picker and check over made-up events.
final class EventDatesUITests: XCTestCase {
  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--event-dates-gallery")
    app.launchArguments.append(contentsOf: extra)
    app.launch()
    return app
  }

  private func written(daysFromToday days: Int, format: String) throws -> String {
    let day = try XCTUnwrap(Calendar(identifier: .gregorian).date(byAdding: .day, value: days, to: Date()))
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter.string(from: day)
  }

  private func message(in app: XCUIApplication) -> XCUIElement {
    app.staticTexts["eventDatesMessage"].firstMatch
  }

  private func passedWarning(in app: XCUIApplication) -> XCUIElement {
    app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "has already passed")).firstMatch
  }

  @MainActor
  func testFarOffEvent_isWrittenWithItsYear_andDoesNotWarn() throws {
    let app = launch()
    let date = try written(daysFromToday: 200, format: "MMM d, yyyy")

    XCTAssertTrue(message(in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(
      message(in: app).label.contains("on \(date)."), "Expected \(date) in: \(message(in: app).label)")
    let picker = app.buttons["quickCommEventPicker"].firstMatch
    XCTAssertTrue(picker.label.contains(date), "Expected \(date) in the picker: \(picker.label)")
    XCTAssertTrue(app.staticTexts["Before you send"].exists)
    XCTAssertFalse(passedWarning(in: app).exists)
  }

  @MainActor
  func testEventThatIsOver_stillWarns() throws {
    let app = launch(["--event-dates-over"])
    let date = try written(daysFromToday: -30, format: "MMM d")

    XCTAssertTrue(message(in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(message(in: app).label.contains("on \(date)"), message(in: app).label)
    XCTAssertTrue(passedWarning(in: app).waitForExistence(timeout: 5))
  }
}
