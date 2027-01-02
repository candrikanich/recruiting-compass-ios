import XCTest

/// The event forms say when an event ends the next day, and a removed end time stays removed (ios#976).
///
/// Launches the Debug-only `--forms-gallery`: the real event forms over made-up events, with no backend.
final class EventEndUITests: XCTestCase {
  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }

  private func open(_ screen: String) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--forms-gallery")
    app.launch()
    let link = app.buttons[screen]
    XCTAssertTrue(link.waitForExistence(timeout: 20))
    link.tap()
    return app
  }

  private func note(in app: XCUIApplication) -> XCUIElement {
    app.staticTexts["next-day-end-note"].firstMatch
  }

  private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true) {
    for _ in 0..<10 where !element.isHittable {
      if up { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
    }
    XCTAssertTrue(element.isHittable, "\(element)")
  }

  /// The switch itself: tapping the middle of a Form row's toggle doesn't flip it.
  private func flip(_ name: String, in app: XCUIApplication, up: Bool = true) {
    let row = app.switches[name].firstMatch
    scrollTo(row, in: app, up: up)
    let before = row.value as? String
    let control = row.switches.firstMatch
    if control.exists { control.tap() } else { row.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5)).tap() }
    XCTAssertNotEqual(row.value as? String, before, name)
  }

  @MainActor
  func testAddForm_showsTheNextDay_andARemovedEndTimeStaysRemoved() throws {
    let app = open("Late event")

    XCTAssertTrue(note(in: app).waitForExistence(timeout: 10))
    XCTAssertTrue(note(in: app).label.contains("May 8, 2027"), note(in: app).label)

    // The picker under More details shows the day that will be saved, not the start day.
    let endDate = app.datePickers["end-date-picker"].firstMatch
    // The picker's own frame never reads as hittable, so scroll until the row is built.
    for _ in 0..<5 where !endDate.waitForExistence(timeout: 1) { app.swipeUp(velocity: .slow) }
    let nextDay = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "May 8, 2027", "May 8, 2027")
    XCTAssertTrue(endDate.descendants(matching: .any).matching(nextDay).firstMatch.exists, endDate.debugDescription)

    flip("End time", in: app)
    XCTAssertFalse(app.datePickers["end-time-picker"].exists)
    flip("Start time", in: app, up: false)
    XCTAssertFalse(note(in: app).exists)
    flip("Start time", in: app)

    let endTime = app.switches["End time"].firstMatch
    scrollTo(endTime, in: app)
    XCTAssertEqual(endTime.value as? String, "0", "the removed end time came back")
  }

  @MainActor
  func testEditForm_showsTheNextDayUntilTheEndTimeGoes() throws {
    let app = open("Edit late event")

    scrollTo(note(in: app), in: app)
    XCTAssertTrue(note(in: app).label.contains("May 8, 2027"), note(in: app).label)

    flip("End time", in: app, up: false)
    XCTAssertTrue(note(in: app).waitForNonExistence(timeout: 5))
  }
}
