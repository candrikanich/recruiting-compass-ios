import XCTest

/// The Parent Playbook card on Home and its screen (ios#1063), on the Debug-only `--home-widgets-gallery tip-…`
/// screens: the app's real root with a family set by hand and fixed answers.
final class ParentPlaybookUITests: XCTestCase {
  private let schoolsTip = "Start with fit. Ask what a good day at this school looks like."

  private func launch(_ scenario: String, textSize: String? = nil) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--home-widgets-gallery", scenario]
    if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
    app.launch()
    XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 20), "\(scenario) never showed Home")
    return app
  }

  private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
    // Short, slow drags: at the largest text size a flick jumps past the card.
    for _ in 0..<30 where !(element.exists && element.isHittable) {
      let isAbove = element.exists && element.frame.midY < app.frame.midY
      let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isAbove ? 0.4 : 0.7))
      let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: isAbove ? 0.65 : 0.45))
      start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }
  }

  private func openHelpCenter(_ app: XCUIApplication) {
    app.tabBars.buttons["More"].tap()
    let row = app.buttons["Help center"]
    XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 5))
    scrollTo(row, in: app)
    row.tap()
    XCTAssertTrue(app.navigationBars["Help center"].waitForExistence(timeout: 5))
  }

  private func openPlaybook(_ app: XCUIApplication) {
    let all = app.buttons["parent-tip-all"]
    XCTAssertTrue(all.waitForExistence(timeout: 10))
    scrollTo(all, in: app)
    all.tap()
    XCTAssertTrue(app.navigationBars["Parent Playbook"].waitForExistence(timeout: 5))
  }

  @MainActor
  func test_parentsHome_showsTheTip_withA44ptDismissButton_thatRemovesIt() {
    let app = launch("tip-schools")

    XCTAssertTrue(app.staticTexts[schoolsTip].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Parent Playbook"].exists)
    let dismiss = app.buttons["Dismiss tip"]
    XCTAssertGreaterThanOrEqual(dismiss.frame.width, 44)
    XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
    XCTAssertGreaterThanOrEqual(app.buttons["parent-tip-link"].frame.height, 44)

    dismiss.tap()
    XCTAssertTrue(app.staticTexts[schoolsTip].waitForNonExistence(timeout: 5))
    XCTAssertFalse(app.buttons["parent-tip-all"].exists)
  }

  @MainActor
  func test_athlete_seesNoCard_andNoWayIntoThePlaybook() {
    let app = launch("tip-athlete")

    XCTAssertFalse(app.staticTexts[schoolsTip].waitForExistence(timeout: 4))
    XCTAssertFalse(app.staticTexts["Parent Playbook"].exists)
    openHelpCenter(app)
    app.swipeUp()
    XCTAssertFalse(app.buttons["help-parent-playbook"].exists)
  }

  @MainActor
  func test_thePlaybookScreen_givesAnAthleteNeitherTheTipsNorTheSwitch() {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--home-widgets-gallery", "tip-athlete-page"]
    app.launch()

    let refusal = app.staticTexts.matching(
      NSPredicate(format: "label BEGINSWITH %@", "This page is for parents and guardians."))
    XCTAssertTrue(refusal.firstMatch.waitForExistence(timeout: 20))
    XCTAssertFalse(app.switches["parent-tips-switch"].exists)
    XCTAssertFalse(app.staticTexts["All tips"].exists)
    XCTAssertFalse(app.staticTexts[schoolsTip].exists)
  }

  @MainActor
  func test_noTip_meansNoCard() {
    let app = launch("tip-none")

    XCTAssertFalse(app.buttons["parent-tip-all"].waitForExistence(timeout: 4))
    XCTAssertFalse(app.staticTexts["Parent Playbook"].exists)
  }

  @MainActor
  func test_eachTipLink_opensItsScreen() {
    for (scenario, label, screen) in [
      ("tip-schools", "See your schools", "Schools"),
      ("tip-calendar", "See your calendar", "Calendar"),
      ("tip-templates", "See message templates", "templates")
    ] {
      let app = launch(scenario)
      let link = app.buttons[label]
      XCTAssertTrue(link.waitForExistence(timeout: 10), scenario)
      scrollTo(link, in: app)
      link.tap()

      let bar = app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS %@", screen)).firstMatch
      XCTAssertTrue(bar.waitForExistence(timeout: 10), "\(label) did not open \(screen)")
      app.terminate()
    }
  }

  @MainActor
  func test_aLinkThisVersionDoesNotKnow_isHidden() {
    let app = launch("tip-unknown-link")

    XCTAssertTrue(app.staticTexts["A tip from a newer server."].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Open the new page"].exists)
    XCTAssertTrue(app.buttons["parent-tip-all"].exists)
  }

  @MainActor
  func test_help_leadsAParentToThePlaybook_whichListsTheTips() {
    let app = launch("tip-schools")
    openHelpCenter(app)
    let entry = app.buttons["help-parent-playbook"]
    scrollTo(entry, in: app)
    entry.tap()

    XCTAssertTrue(app.navigationBars["Parent Playbook"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts[schoolsTip].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Coaches want to hear from your athlete."].exists)
    XCTAssertTrue(app.staticTexts["Short ideas for supporting your athlete without taking over."].exists)
    XCTAssertFalse(app.buttons["Open the new page"].exists)
  }

  @MainActor
  func test_turningTipsOff_removesTheCardFromHome() {
    let app = launch("tip-schools")
    openPlaybook(app)
    let toggle = app.switches["parent-tips-switch"]
    XCTAssertTrue(toggle.waitForExistence(timeout: 5))
    XCTAssertEqual(toggle.value as? String, "1")
    toggle.switches.firstMatch.tap()
    XCTAssertEqual(toggle.value as? String, "0")

    app.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts[schoolsTip].waitForNonExistence(timeout: 5))
  }

  @MainActor
  func test_failures_areSaid_andCanBeTriedAgain() {
    let app = launch("tip-failing")
    let dismiss = app.buttons["Dismiss tip"]
    XCTAssertTrue(dismiss.waitForExistence(timeout: 10))
    scrollTo(dismiss, in: app)
    dismiss.tap()
    let failure = app.staticTexts["Couldn't dismiss that tip. Please try again."]
    XCTAssertTrue(failure.waitForExistence(timeout: 5))
    // On screen without scrolling: existing isn't enough when the tab bar or a header can cover it.
    XCTAssertTrue(failure.isHittable)
    XCTAssertLessThanOrEqual(failure.frame.maxY, app.tabBars.firstMatch.frame.minY)
    XCTAssertGreaterThanOrEqual(failure.frame.minY, app.navigationBars["Home"].frame.maxY)
    XCTAssertTrue(app.staticTexts[schoolsTip].exists)
    XCTAssertTrue(dismiss.exists)

    openPlaybook(app)
    XCTAssertTrue(
      app.staticTexts["Couldn't load the tips. Check your connection and try again."].waitForExistence(timeout: 5))
    let toggle = app.switches["parent-tips-switch"]
    toggle.switches.firstMatch.tap()
    XCTAssertTrue(
      app.staticTexts["Couldn't save that. Check your connection and try again."].waitForExistence(timeout: 5))
    XCTAssertEqual(toggle.value as? String, "1")

    app.buttons["parent-tips-retry"].tap()
    XCTAssertTrue(app.staticTexts["Coaches want to hear from your athlete."].waitForExistence(timeout: 5))
  }

  @MainActor
  func test_atTheLargestTextSize_theTipAndItsControlsStayReachable() {
    let app = launch("tip-schools", textSize: "UICTContentSizeCategoryAccessibilityXXXL")
    let tip = app.staticTexts[schoolsTip]
    XCTAssertTrue(tip.waitForExistence(timeout: 10))
    for identifier in ["parent-tip-dismiss", "parent-tip-link", "parent-tip-all"] {
      let button = app.buttons[identifier]
      scrollTo(button, in: app)
      XCTAssertTrue(button.isHittable, identifier)
      XCTAssertGreaterThanOrEqual(button.frame.height, 44, identifier)
    }
    XCTAssertLessThanOrEqual(tip.frame.maxX, app.frame.maxX)
  }
}
