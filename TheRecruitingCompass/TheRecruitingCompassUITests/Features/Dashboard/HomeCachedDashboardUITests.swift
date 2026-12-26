import XCTest

/// ios#868: what Home shows while it is painted from the saved dashboard. Runs on the Debug-only
/// `--home-widgets-gallery` screen, which drives the real note and stat cards without a backend.
final class HomeCachedDashboardUITests: XCTestCase {
  private func launch(_ scenario: String) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--home-widgets-gallery", scenario]
    app.launch()
    XCTAssertTrue(app.buttons["Finish refresh"].waitForExistence(timeout: 15))
    return app
  }

  private func note(_ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: "dashboardCacheNote").firstMatch
  }

  @MainActor
  func test_savedDashboardShowsItsAgeThenTheFreshOneReplacesIt() {
    let app = launch("cached")

    XCTAssertTrue(note(app).waitForExistence(timeout: 5))
    XCTAssertEqual(note(app).label, "Updated 2 hours ago")
    XCTAssertTrue(app.buttons["View all schools, 9 total"].exists)

    app.buttons["Finish refresh"].tap()

    XCTAssertTrue(app.buttons["View all schools, 3 total"].waitForExistence(timeout: 5))
    XCTAssertFalse(note(app).exists)
  }

  @MainActor
  func test_refusedRefreshRemovesTheSavedDashboard() {
    let app = launch("cached-denied")
    XCTAssertTrue(app.buttons["View all schools, 9 total"].waitForExistence(timeout: 5))
    XCTAssertTrue(note(app).exists)

    app.buttons["Finish refresh"].tap()

    XCTAssertTrue(note(app).waitForNonExistence(timeout: 5))
    XCTAssertFalse(app.buttons["View all schools, 9 total"].exists)
  }

  @MainActor
  func test_failedRefreshKeepsTheSavedDashboardAndSaysSo() {
    let app = launch("cached-failed")

    XCTAssertTrue(note(app).waitForExistence(timeout: 5))
    XCTAssertEqual(note(app).label, "Couldn't refresh. Showing your last view.")
    XCTAssertTrue(app.buttons["View all schools, 9 total"].exists)
  }
}
