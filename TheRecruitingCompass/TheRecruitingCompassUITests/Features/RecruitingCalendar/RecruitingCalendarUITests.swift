import XCTest

/// ios#1059: what the recruiting calendar shows for each kind of profile. Runs on the Debug-only
/// `--recruiting-calendar-gallery` screen, which drives the real widget on 2027-01-08 without a backend.
final class RecruitingCalendarUITests: XCTestCase {
  private let noDivision = "We don't know the division, so there's no recruiting calendar to show."

  private let seasonEnded = NSPredicate(format: "label CONTAINS %@", "season, which has ended")

  private func launch(_ scenario: String, textSize: String? = nil, timeZone: String? = nil) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    if let timeZone { app.launchEnvironment["TZ"] = timeZone }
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
    // 2027-01-08 is inside the season.
    XCTAssertFalse(app.staticTexts.matching(seasonEnded).firstMatch.exists)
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
    // Milestone dates are formatted for the device's zone, so the expected date needs a known one.
    let app = launch("football", timeZone: "America/New_York")

    XCTAssertTrue(message(app).waitForExistence(timeout: 5))
    XCTAssertEqual(message(app).label, "FBS and FCS football have different dates. Which one?")
    XCTAssertFalse(period(app).exists)
    // Both subdivisions share the signing days, so they show before one is picked.
    XCTAssertTrue(app.staticTexts["Regular (National) Signing Day (Football)"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Feb 3, 2027"].exists)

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

  /// Picks a team, changes the profile under the widget, and expects the question again with nothing picked.
  private func assertAsksAgain(
    _ app: XCUIApplication, pick: String, after changes: [String], _ note: String,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertTrue(app.buttons[pick].waitForExistence(timeout: 5), note, file: file, line: line)
    app.buttons[pick].tap()
    XCTAssertTrue(period(app).waitForExistence(timeout: 5), note, file: file, line: line)

    changes.forEach { app.buttons[$0].tap() }

    XCTAssertTrue(message(app).waitForExistence(timeout: 5), note, file: file, line: line)
    XCTAssertFalse(period(app).exists, note, file: file, line: line)
    XCTAssertFalse(app.buttons[pick].isSelected, note, file: file, line: line)
  }

  @MainActor
  func test_aTeamPickDoesNotCarryOverToAnotherAthlete() {
    assertAsksAgain(launch("unknown-gender"), pick: "Women's", after: ["Second athlete"], "switch")
  }

  @MainActor
  func test_aSubdivisionPickDoesNotCarryOverToAnotherAthlete() {
    assertAsksAgain(launch("football"), pick: "FCS", after: ["Second athlete"], "switch")
  }

  @MainActor
  func test_aPickDoesNotCarryOverWhenTheFamilyIsBrieflyUnknownBetweenAthletes() {
    assertAsksAgain(launch("football"), pick: "FCS", after: ["No family", "Second athlete"], "through nil")
  }

  @MainActor
  func test_aPickDoesNotCarryBackToTheFirstAthlete() {
    let app = launch("football")
    XCTAssertTrue(app.buttons["Second athlete"].waitForExistence(timeout: 5))
    app.buttons["Second athlete"].tap()

    assertAsksAgain(app, pick: "FCS", after: ["First athlete"], "switched back")
  }

  /// The family id arriving, or dropping and coming back for the same athlete, keeps what the person picked.
  @MainActor
  func test_aPickSurvivesTheFamilyLoading() {
    let app = launch("football-loading")
    XCTAssertTrue(app.buttons["FCS"].waitForExistence(timeout: 5))
    app.buttons["FCS"].tap()
    XCTAssertTrue(period(app).waitForExistence(timeout: 5))

    for change in ["First athlete", "No family", "First athlete"] {
      app.buttons[change].tap()

      XCTAssertTrue(period(app).exists, change)
      XCTAssertTrue(app.buttons["FCS"].isSelected, change)
    }

    app.buttons["Second athlete"].tap()

    XCTAssertTrue(message(app).waitForExistence(timeout: 5))
    XCTAssertFalse(period(app).exists)
  }

  @MainActor
  func test_aPickDoesNotSurviveAChangeOfSport() {
    assertAsksAgain(
      launch("unknown-gender"), pick: "Women's", after: ["Play baseball", "Play lacrosse"], "team, sport changed")
    assertAsksAgain(
      launch("football"), pick: "FCS", after: ["Play baseball", "Play football"], "subdivision, sport changed")
  }

  @MainActor
  func test_aTeamPickDoesNotSurviveAChangeOfSavedGender() {
    assertAsksAgain(launch("unknown-gender"), pick: "Women's", after: ["Save gender", "Clear gender"], "gender")
  }

  private func periodText(_ scenario: String) -> String {
    let app = launch(scenario)
    XCTAssertTrue(period(app).waitForExistence(timeout: 5), scenario)
    return period(app).label
  }

  @MainActor
  func test_aSportsStricterRuleReplacesThePeriodsDefinition() {
    let july = periodText("womens-basketball-july")
    XCTAssertTrue(july.contains("Evaluation period"), july)
    XCTAssertTrue(july.contains("coaches can't call, message or talk with you or your family"), july)
    XCTAssertFalse(july.contains("talk with you in person on their own campus"), july)

    let september = periodText("mens-lacrosse-september")
    XCTAssertTrue(september.contains("Contact period"), september)
    XCTAssertTrue(september.contains("lacrosse coaches can't watch athletes compete"), september)
    XCTAssertFalse(september.contains("watch you compete, and call"), september)
  }

  @MainActor
  func test_womensBasketballOffCampusRuleDependsOnTheGraduationYear() {
    let limit = "off campus only once you're a senior"
    let definition = "watch you compete, and call or message you"

    let junior = periodText("womens-basketball-junior")
    XCTAssertTrue(junior.contains(limit), junior)
    XCTAssertFalse(junior.contains(definition), junior)

    let senior = periodText("womens-basketball-senior")
    XCTAssertFalse(senior.contains(limit), senior)
    XCTAssertTrue(senior.contains(definition), senior)
  }

  /// A limit that forbids nothing is added to the definition, not put in its place.
  @MainActor
  func test_aSportsExtraNoteIsShownWithThePeriodsDefinition() {
    let text = periodText("softball-august")

    XCTAssertTrue(text.contains("they can only talk with you in person on their own campus"), text)
    XCTAssertTrue(text.contains("only be allowed at certain events"), text)
  }

  @MainActor
  func test_aFreshmanIsNotShownApplicationDeadlines() {
    let deadline = "Regular Decision Deadline (Typical)"
    let anyone = launch("d1")
    XCTAssertTrue(anyone.staticTexts[deadline].waitForExistence(timeout: 5))

    let freshman = launch("freshman")
    XCTAssertFalse(freshman.staticTexts[deadline].exists)
  }

  @MainActor
  func test_theSeasonEndedNoteShowsOnlyWhereThereIsACalendar() {
    let divisionOne = launch("after-season")
    XCTAssertTrue(divisionOne.staticTexts.matching(seasonEnded).firstMatch.waitForExistence(timeout: 5))

    let divisionThree = launch("d3-after-season")
    XCTAssertTrue(message(divisionThree).waitForExistence(timeout: 5))
    XCTAssertFalse(divisionThree.staticTexts.matching(seasonEnded).firstMatch.exists)
  }

  @MainActor
  func test_divisionsWithoutACalendarLinkToTheirRules() {
    for (scenario, title) in ["d3": "NCAA rules", "naia": "NAIA guide"] {
      let app = launch(scenario)

      XCTAssertTrue(
        app.links[title].waitForExistence(timeout: 5) || app.buttons[title].exists, scenario)
    }
  }
}
