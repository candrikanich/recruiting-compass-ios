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

  /// Rule 5 as written: the hint depends only on at least one widget being hidden for being empty. Another widget
  /// still loading or having failed neither adds to nor removes the reason.
  @MainActor
  func test_hintShowsWhileAnotherWidgetIsLoadingOrFailed_asLongAsOneIsHiddenForBeingEmpty() {
    let app = launch("mixed")

    XCTAssertFalse(app.staticTexts["Action items"].exists, "loaded and empty: hidden")
    XCTAssertTrue(app.staticTexts["Upcoming events"].exists, "its read failed: kept, not hidden as empty")
    XCTAssertTrue(app.staticTexts["Interaction trends (30 days)"].exists, "still loading: kept")
    XCTAssertEqual(app.staticTexts.matching(identifier: "dashboard-empty-widgets-hint").count, 1)
  }

  /// iPad renders the widget block twice (main column and sidebar); only one of them may carry the hint.
  @MainActor
  func test_iPadLayout_showsTheHintExactlyOnce() {
    let app = launch("new-regular")

    XCTAssertTrue(hint(app).waitForExistence(timeout: 5), "something is hidden, so the hint shows")
    XCTAssertEqual(
      app.staticTexts.matching(identifier: "dashboard-empty-widgets-hint").count, 1,
      "the sidebar pass leaves the hint to the main column"
    )
  }

  // MARK: - Dashboard settings note

  private let noteText = "Shown when there's data"
  /// The labels Dashboard settings gives each widget row (`DashboardWidgetID.label`).
  private let hideableLabels = [
    "Action items", "Coaches follow-up", "Events summary", "At A glance", "Performance", "Interaction trend",
    "Recent activity"
  ]
  private let alwaysShownLabels = ["Quick tasks", "Recruiting calendar"]

  /// Form rows are lazy, so scroll top to bottom once and record, for each label, whether a row with that label was
  /// seen and whether one of them carried the note. (The stats cards grid above also has a "Performance" tile, so a
  /// label alone does not pick out a widget row; "label and note in one row" does.)
  private func settingsRows(in app: XCUIApplication, labels: [String]) -> (seen: Set<String>, withNote: Set<String>) {
    var seen = Set<String>()
    var withNote = Set<String>()
    for _ in 0..<30 {
      for label in labels {
        let rows = app.cells.containing(.staticText, identifier: label)
        if rows.firstMatch.exists { seen.insert(label) }
        if rows.containing(.staticText, identifier: noteText).firstMatch.exists { withNote.insert(label) }
      }
      if seen.count == labels.count && withNote.count + alwaysShownLabels.count >= labels.count { break }
      // A short drag, so no row is scrolled past between two looks.
      let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
      start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)))
    }
    return (seen, withNote)
  }

  @MainActor
  func test_dashboardSettings_notesShownWhenThereIsDataOnHideableWidgetsOnly() {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--home-widgets-gallery", "settings"]
    app.launch()
    XCTAssertTrue(app.cells.firstMatch.waitForExistence(timeout: 15), "the settings screen rendered")

    let rows = settingsRows(in: app, labels: hideableLabels + alwaysShownLabels)

    for label in hideableLabels {
      XCTAssertTrue(rows.withNote.contains(label), "\(label) has a row that says it is shown when there's data")
    }
    for label in alwaysShownLabels {
      XCTAssertTrue(rows.seen.contains(label), "\(label) has a settings row")
      XCTAssertFalse(rows.withNote.contains(label), "\(label) is never hidden, so its row carries no note")
    }
  }
}
