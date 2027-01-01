import XCTest

/// ios#1059: what the recruiting calendar shows for each kind of profile. Runs on the Debug-only
/// `--recruiting-calendar-gallery` screen, which drives the real widget on 2027-01-08 without a backend.
final class RecruitingCalendarUITests: XCTestCase {
  private let noDivision = "We don't know the division, so there's no recruiting calendar to show."

  private func launch(_ scenario: String, textSize: String? = nil) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--recruiting-calendar-gallery", scenario]
    if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
    app.launch()
    XCTAssertTrue(app.staticTexts["Upcoming"].waitForExistence(timeout: 15))
    return app
  }

  private func message(_ app: XCUIApplication) -> XCUIElement {
    app.staticTexts["recruiting-calendar-message"]
  }

  private func period(_ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: "recruiting-calendar-period").firstMatch
  }

  @MainActor
  func test_divisionOneNamesTheDivisionAndSaysWhatTheDeadPeriodAllows() {
    let app = launch("d1")

    XCTAssertTrue(period(app).waitForExistence(timeout: 5))
    XCTAssertTrue(period(app).label.contains("Right now, Division I"), period(app).label)
    XCTAssertTrue(period(app).label.contains("Dead period"), period(app).label)
    XCTAssertTrue(period(app).label.contains("they can still call and message you"), period(app).label)
    XCTAssertFalse(message(app).exists)
  }

  @MainActor
  func test_divisionsWithoutACalendarSaySoAndShowNoPeriod() {
    let expected = [
      "d3": "Division III has no recruiting calendar, but contact rules still apply.",
      "naia": "The NAIA has no recruiting calendar, but contact rules still apply.",
      "juco": "We don't have recruiting calendar information for junior colleges.",
      "no-division": noDivision,
      "no-sport": "Add the athlete's sport in their profile to see the recruiting calendar.",
    ]
    for (scenario, text) in expected {
      let app = launch(scenario)

      XCTAssertTrue(message(app).waitForExistence(timeout: 5), scenario)
      XCTAssertEqual(message(app).label, text, scenario)
      XCTAssertFalse(period(app).exists, scenario)
      XCTAssertFalse(app.buttons["View source"].exists || app.links["View source"].exists, scenario)
    }
  }

  @MainActor
  func test_unknownGenderShowsNoCalendarUntilATeamIsPicked() {
    let app = launch("unknown-gender")

    XCTAssertTrue(message(app).waitForExistence(timeout: 5))
    XCTAssertEqual(message(app).label, "Men's and women's lacrosse have different dates. Which team?")
    XCTAssertFalse(period(app).exists)
    XCTAssertFalse(app.buttons["Men's"].isSelected)
    XCTAssertFalse(app.buttons["Women's"].isSelected)

    app.buttons["Women's"].tap()

    XCTAssertTrue(period(app).waitForExistence(timeout: 5))
    XCTAssertFalse(message(app).exists)
    XCTAssertTrue(app.buttons["Men's"].exists)
  }

  @MainActor
  func test_footballShowsNoCalendarUntilASubdivisionIsPicked() {
    let app = launch("football")

    XCTAssertTrue(message(app).waitForExistence(timeout: 5))
    XCTAssertEqual(message(app).label, "FBS and FCS football have different dates. Which one?")
    XCTAssertFalse(period(app).exists)

    app.buttons["FCS"].tap()

    XCTAssertTrue(period(app).waitForExistence(timeout: 5))
    XCTAssertFalse(message(app).exists)
  }

  @MainActor
  func test_mensVolleyballUsesOtherAndBeachVolleyballItsOwnCalendar() {
    let mens = launch("mens-volleyball")
    XCTAssertTrue(message(mens).waitForExistence(timeout: 5))
    XCTAssertTrue(
      message(mens).label.hasPrefix("The NCAA doesn't set a period for this sport today."), message(mens).label)

    let beach = launch("beach-volleyball")
    XCTAssertTrue(period(beach).waitForExistence(timeout: 5))
    XCTAssertTrue(period(beach).label.contains("Evaluation period"), period(beach).label)
  }

  @MainActor
  func test_noCalendarTextWrapsInFullAtTheLargestTextSize() {
    let app = launch("no-division", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    let text = message(app)

    XCTAssertTrue(text.waitForExistence(timeout: 5))
    XCTAssertEqual(text.label, noDivision)
    XCTAssertTrue(app.windows.firstMatch.frame.minX <= text.frame.minX)
    XCTAssertTrue(text.frame.maxX <= app.windows.firstMatch.frame.maxX)
    // One line at this size is about 60pt; the whole sentence needs several.
    XCTAssertGreaterThan(text.frame.height, 150)
  }
}
