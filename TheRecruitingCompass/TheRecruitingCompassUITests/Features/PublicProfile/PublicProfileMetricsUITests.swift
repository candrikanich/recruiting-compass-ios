import XCTest

/// Metrics in the public profile preview (ios#1052): each says where it came from and when, none is called verified.
///
/// Launches the Debug-only `--public-metrics-gallery`: the real `PublicTab` over stub services.
final class PublicProfileMetricsUITests: XCTestCase {
  private static let leftOff =
    "Left off the public profile until a source is added: ERA. \"Self-reported\" is fine."

  private static let cards = [
    ("velocity", "Fastball Velocity, 84.0 mph, Team stats, Mar 1, 2026"),
    ("batting_avg", "Batting Average, .410, Coach, May 2, 2026"),
    ("exit_velo", "Exit Velocity, 91.0 mph, Official results, Oct 4, 2026"),
    ("sixty_time", "60-Yard Dash, 6.90 sec, Self-reported, Sep 1, 2026")
  ]

  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }

  private func launch(_ extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--public-metrics-gallery")
    app.launchArguments.append(contentsOf: extra)
    app.launch()
    return app
  }

  private func card(_ key: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)["publicMetric-\(key)"].firstMatch
  }

  /// The preview's metrics section. The editor's section list carries the same words, so scope to it.
  private func metricsSection(in app: XCUIApplication) -> XCUIElement {
    app.otherElements["publicMetricsSection"].firstMatch
  }

  private func text(containing fragment: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS[c] %@", fragment)).firstMatch
  }

  private func scroll(to element: XCUIElement, in app: XCUIApplication) {
    for _ in 0..<20 where !(element.exists && element.isHittable) { app.swipeUp() }
  }

  private func attachScreenshot(_ app: XCUIApplication, named name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  @MainActor
  func testFourSourcedMetricsEachReadWithSourceAndDate() {
    let app = launch()
    let heading = metricsSection(in: app).staticTexts["Athletic metrics"]
    XCTAssertTrue(app.staticTexts["What coaches see"].waitForExistence(timeout: 15))
    // The web page prints the year without a thousands separator.
    XCTAssertTrue(text(containing: "Class of 2028", in: app).exists)
    scroll(to: heading, in: app)
    XCTAssertTrue(heading.exists)
    for (key, spoken) in Self.cards {
      let element = card(key, in: app)
      XCTAssertTrue(element.waitForExistence(timeout: 5), "Missing the \(key) card")
      XCTAssertEqual(element.label, spoken)
    }
    XCTAssertFalse(card("pop_time", in: app).exists, "Only four metrics show")
    XCTAssertFalse(card("era", in: app).exists, "A metric with no source is left off")
    XCTAssertTrue(text(containing: "NCAA ID", in: app).exists)
    XCTAssertFalse(text(containing: "verified", in: app).exists)
    // Drawn order: primary, then verified, then newest.
    let frames = Self.cards.map { card($0.0, in: app).frame }
    XCTAssertEqual(frames[0].minY, frames[1].minY, accuracy: 1)
    XCTAssertLessThan(frames[0].minX, frames[1].minX)
    XCTAssertLessThan(frames[0].maxY, frames[2].minY)
    XCTAssertLessThan(frames[2].minX, frames[3].minX)
    scroll(to: card("sixty_time", in: app), in: app)
    attachScreenshot(app, named: "public-metrics")
  }

  @MainActor
  func testLeftOffNoteNamesTheMetricAndOpensPerformance() {
    let app = launch()
    let note = app.staticTexts["publicMetricsLeftOff"]
    XCTAssertTrue(app.staticTexts["What coaches see"].waitForExistence(timeout: 15))
    scroll(to: note, in: app)
    XCTAssertEqual(note.label, Self.leftOff)
    attachScreenshot(app, named: "public-metrics-left-off")
    let add = app.buttons["Add a source"]
    scroll(to: add, in: app)
    XCTAssertGreaterThanOrEqual(add.frame.height, 44)
    add.tap()
    XCTAssertTrue(app.navigationBars["Performance metrics"].waitForExistence(timeout: 10))
    app.buttons["Done"].tap()
    XCTAssertTrue(app.navigationBars["Performance metrics"].waitForNonExistence(timeout: 10))
    // The stub's ERA has a source by now, so a preview that reads again drops the note.
    XCTAssertTrue(note.waitForNonExistence(timeout: 10), "The preview reads the metrics again on return")
  }

  @MainActor
  func testWithNoSourcedMetricTheSectionIsLeftOutAndTheNoteRemains() {
    let app = launch(["--public-metrics-unsourced"])
    let note = app.staticTexts["publicMetricsLeftOff"]
    XCTAssertTrue(app.staticTexts["What coaches see"].waitForExistence(timeout: 15))
    scroll(to: note, in: app)
    XCTAssertEqual(note.label, Self.leftOff)
    // Below the metrics section in the preview, so the section would have been drawn by now.
    let school = text(containing: "Mesa Ridge High School", in: app)
    scroll(to: school, in: app)
    XCTAssertTrue(school.exists)
    XCTAssertFalse(metricsSection(in: app).exists)
    XCTAssertFalse(text(containing: "NCAA ID", in: app).exists, "The recruiting profiles hide with the section")
    XCTAssertFalse(text(containing: "verified", in: app).exists)
    XCTAssertFalse(text(containing: "No metrics", in: app).exists)
  }

  @MainActor
  func testFailedMetricsLoadStillShowsTheRestOfThePreview() {
    let app = launch(["--public-metrics-load-fails"])
    XCTAssertTrue(app.staticTexts["What coaches see"].waitForExistence(timeout: 15))
    let school = text(containing: "Mesa Ridge High School", in: app)
    scroll(to: school, in: app)
    XCTAssertTrue(school.exists)
    XCTAssertFalse(metricsSection(in: app).exists)
    XCTAssertFalse(app.staticTexts["publicMetricsLeftOff"].exists)
  }

  @MainActor
  func testLargestTextStacksTheMetricsOneToARowWithinTheScreen() {
    let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    let first = card("velocity", in: app)
    scroll(to: first, in: app)
    XCTAssertTrue(first.exists)
    let frames = Self.cards.map { card($0.0, in: app).frame }
    let width = app.windows.firstMatch.frame.width
    for frame in frames {
      XCTAssertGreaterThanOrEqual(frame.minX, 0)
      XCTAssertLessThanOrEqual(frame.maxX, width)
      XCTAssertEqual(frame.minX, frames[0].minX, accuracy: 1)
    }
    XCTAssertLessThanOrEqual(frames[0].maxY, frames[1].minY)
    let ncaa = text(containing: "NCAA ID", in: app)
    // A chip that scrolls sideways reports its clipped frame, so width can't tell. One line is about 55 points tall
    // at this size and the wrapped ID is two.
    XCTAssertGreaterThan(ncaa.frame.height, 75, "The recruiting ID wraps instead of running off the screen")
    XCTAssertLessThanOrEqual(ncaa.frame.maxX, width)
    attachScreenshot(app, named: "public-metrics-largest-text")
    scroll(to: card("batting_avg", in: app), in: app)
    attachScreenshot(app, named: "public-metrics-largest-text-2")
  }
}
