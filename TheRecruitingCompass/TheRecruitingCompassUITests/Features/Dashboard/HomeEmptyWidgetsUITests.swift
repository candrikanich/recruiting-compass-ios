import XCTest

/// ios#426: what a Home screen shows while its data widgets are empty, loaded, loading or failed. Runs on the
/// Debug-only `--home-widgets-gallery` screen, which drives the real widget stack and hint without a backend.
final class HomeEmptyWidgetsUITests: XCTestCase {
  /// Every widget that hides while empty, as the user reads it.
  private let dataWidgetTitles = [
    "Action items", "Upcoming events", "Coaches needing follow-up", "Interaction trends (30 days)",
    "At a glance", "Performance metrics", "Recent activity"
  ]
  /// The ones a still-loading or failed account keeps on screen. At a glance and Performance already need loaded
  /// stats / metrics to render, so they are absent there for reasons that predate hiding.
  private var keptWhileLoadingOrFailed: [String] {
    dataWidgetTitles.filter { !["At a glance", "Performance metrics"].contains($0) }
  }

  private func launch(_ scenario: String) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--home-widgets-gallery", scenario]
    app.launch()
    XCTAssertTrue(app.staticTexts["Quick tasks"].waitForExistence(timeout: 15), "Quick tasks never hides")
    return app
  }

  private func hint(_ app: XCUIApplication) -> XCUIElement {
    app.staticTexts["dashboard-empty-widgets-hint"]
  }

  @MainActor
  func test_newAccount_showsOnlyTheAlwaysOnWidgetsAndOneHint() {
    let app = launch("new")

    for title in dataWidgetTitles {
      XCTAssertFalse(app.staticTexts[title].exists, "\(title) is hidden while empty")
    }
    XCTAssertTrue(app.staticTexts["Recruiting calendar"].exists, "the calendar never hides")
    XCTAssertEqual(app.staticTexts.matching(identifier: "dashboard-empty-widgets-hint").count, 1)
    XCTAssertEqual(
      hint(app).label, "More widgets appear as you add coaches, events and interactions."
    )
    XCTAssertFalse(app.staticTexts["No action items at this time"].exists, "no per-widget empty state is left behind")
    XCTAssertFalse(app.buttons["dashboard-empty-widgets-hint"].exists, "the hint is text, not a button")
  }

  @MainActor
  func test_accountWithData_rendersTheDataWidgetsAndNoHint() {
    let app = launch("established")

    for title in dataWidgetTitles {
      XCTAssertTrue(app.staticTexts[title].exists, "\(title) shows once it has data")
    }
    XCTAssertFalse(hint(app).exists, "nothing hidden, nothing to explain")
  }

  @MainActor
  func test_whileLoading_keepsEveryWidgetAndShowsNoHint() {
    let app = launch("loading")

    for title in keptWhileLoadingOrFailed {
      XCTAssertTrue(app.staticTexts[title].exists, "\(title) keeps its placeholder until it has loaded")
    }
    XCTAssertFalse(hint(app).exists)
  }

  @MainActor
  func test_afterAFailedLoad_keepsEveryWidgetAndShowsNoHint() {
    let app = launch("failed")

    for title in keptWhileLoadingOrFailed {
      XCTAssertTrue(app.staticTexts[title].exists, "\(title) is shown, not hidden as empty, when its read failed")
    }
    XCTAssertFalse(hint(app).exists)
  }
}
