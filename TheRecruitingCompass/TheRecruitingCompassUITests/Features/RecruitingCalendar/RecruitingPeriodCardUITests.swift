import XCTest

/// ios#1060: the school page's "What coaches can do right now" card. Runs on the Debug-only
/// `--recruiting-period-gallery` screen, which drives the real card on a fixed day without a backend.
final class RecruitingPeriodCardUITests: XCTestCase {
  private let failureText = "Couldn't load the athlete's details. Check your connection and try again."

  private func launch(_ scenario: String, extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--recruiting-period-gallery", scenario] + extra
    app.launch()
    XCTAssertTrue(app.staticTexts["What coaches can do right now"].waitForExistence(timeout: 15))
    return app
  }

  private func element(_ app: XCUIApplication, _ label: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
  }

  private func headline(_ app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: "period-headline").firstMatch
  }

  @MainActor
  func test_thePeriodIsReadWithItsDates_andYesAndNoAreSaidInWords() {
    let app = launch("d1")

    XCTAssertTrue(headline(app).waitForExistence(timeout: 5))
    XCTAssertEqual(
      headline(app).label, "Quiet period. Through Jan 6, 2027. Next: Dead period, Jan 7 to Jan 10")
    XCTAssertTrue(element(app, "Coaches can: Talk with you in person on their campus").exists)
    XCTAssertTrue(element(app, "Coaches can't: Watch you compete in person or visit your school").exists)
    XCTAssertTrue(element(app, "Rules change. Confirm with the NCAA or the school.").exists)
    XCTAssertTrue(app.links["Check the NCAA's rules"].exists || app.buttons["Check the NCAA's rules"].exists)
  }

  @MainActor
  func test_aFailedLoadOffersTryAgain_andNeverGuessesAPeriod() {
    let app = launch("failure")

    XCTAssertTrue(element(app, failureText).waitForExistence(timeout: 5))
    XCTAssertFalse(headline(app).exists)

    app.buttons["Try again"].tap()

    XCTAssertTrue(headline(app).waitForExistence(timeout: 5))
    XCTAssertFalse(element(app, failureText).exists)
  }

  /// ios#1111: the pull redraws the page before the athlete is read again.
  @MainActor
  func test_pullingToRefreshAfterAFailedLoad_showsTheCard() {
    let app = launch("failure")
    XCTAssertTrue(element(app, failureText).waitForExistence(timeout: 5))

    let page = app.scrollViews.firstMatch
    page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
      .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))

    XCTAssertTrue(app.staticTexts["Pulls: 1"].waitForExistence(timeout: 5), "the pull never started")
    XCTAssertTrue(headline(app).waitForExistence(timeout: 5), "the pull didn't update the card")
    XCTAssertFalse(element(app, failureText).exists)
  }

  @MainActor
  func test_footballAsksFbsOrFcs_andDropsTheAnswerForAnotherAthlete() {
    let app = launch("football")

    XCTAssertTrue(app.buttons["FCS"].waitForExistence(timeout: 5))
    XCTAssertFalse(headline(app).exists)
    app.buttons["FCS"].tap()
    XCTAssertTrue(headline(app).waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["FCS"].isSelected)
    app.buttons["FBS"].tap()
    XCTAssertTrue(app.buttons["FBS"].isSelected)
    XCTAssertFalse(app.buttons["FCS"].isSelected)

    app.buttons["Second athlete"].tap()

    // The second athlete plays softball: no question, and softball's own period.
    XCTAssertTrue(headline(app).waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["FCS"].exists)
    app.buttons["First athlete"].tap()
    XCTAssertTrue(app.buttons["FCS"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["FBS"].isSelected)
    XCTAssertFalse(headline(app).exists)
  }

  @MainActor
  func test_unknownGenderAsksWhichTeam() {
    let app = launch("unknown-gender")

    XCTAssertTrue(
      element(app, "Men's and women's basketball have different dates. Which team?").waitForExistence(timeout: 5))
    XCTAssertFalse(headline(app).exists)

    app.buttons["Women's"].tap()

    XCTAssertTrue(headline(app).waitForExistence(timeout: 5))
    XCTAssertTrue(headline(app).label.hasPrefix("Evaluation period."), headline(app).label)
  }

  @MainActor
  func test_divisionThreeSaysItHasNoCalendar_andAMissingSportSaysWhatIsMissing() {
    let divisionThree = launch("d3")
    XCTAssertTrue(element(divisionThree, "Division III has no recruiting calendar, but contact rules still apply.")
      .waitForExistence(timeout: 5))
    XCTAssertFalse(headline(divisionThree).exists)

    let noSport = launch("no-sport")
    XCTAssertTrue(element(noSport, "We need the athlete's sport to show this school's recruiting period.")
      .waitForExistence(timeout: 5))
    noSport.buttons["Update athlete details"].tap()
    XCTAssertTrue(noSport.alerts["Athlete details"].waitForExistence(timeout: 5))
  }

  /// Also keeps screenshots of the card in dark mode at the largest text size.
  @MainActor
  func test_atTheLargestTextSizeInDarkMode_theTextWrapsOnScreen() {
    XCUIDevice.shared.appearance = .dark
    defer { XCUIDevice.shared.appearance = .light }
    let app = launch("d1", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    let row = element(app, "Coaches can't: Watch you compete in person or visit your school")

    XCTAssertTrue(row.waitForExistence(timeout: 5))
    let screen = app.windows.firstMatch.frame
    for item in [headline(app), row, element(app, "Rules change. Confirm with the NCAA or the school.")] {
      XCTAssertGreaterThanOrEqual(item.frame.minX, screen.minX, item.label)
      XCTAssertLessThanOrEqual(item.frame.maxX, screen.maxX, item.label)
    }
    // One line at this size is about 60pt; the whole sentence needs several.
    XCTAssertGreaterThan(row.frame.height, 150)
    for page in 1...4 {
      let shot = XCTAttachment(screenshot: app.screenshot())
      shot.name = "period-card-dark-xxxl-\(page)"
      shot.lifetime = .keepAlways
      add(shot)
      app.swipeUp()
    }
  }
}
