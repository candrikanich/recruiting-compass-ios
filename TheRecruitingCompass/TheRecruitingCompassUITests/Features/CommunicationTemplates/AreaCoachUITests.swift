import XCTest

/// ios#1034: finding and saving the coach who recruits an athlete's area. Runs on the Debug-only
/// `--area-coach-gallery` screens: the real message sheet, school card and coach page, no backend.
final class AreaCoachUITests: XCTestCase {
  private func launch(_ scenario: String) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    // Nothing here needs a backend, and none may be reached.
    app.launchEnvironment["SUPABASE_URL"] = "http://127.0.0.1:9"
    app.launchArguments += ["--area-coach-gallery", scenario]
    app.launch()
    return app
  }

  private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
    app.descendants(matching: .any).matching(identifier: id).firstMatch
  }

  private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
    for _ in 0..<6 where !(element.exists && element.isHittable) {
      app.swipeUp(velocity: .slow)
    }
  }

  private func type(_ text: String, into field: XCUIElement, _ app: XCUIApplication) {
    scroll(app, to: field)
    field.tap()
    field.typeText(text)
  }

  /// Opens "Find my area coach", fills it in and goes to the preview.
  private func writeQuestion(_ app: XCUIApplication, tickSave: Bool) {
    let goal = element(app, "messageGoal-areaCoach")
    XCTAssertTrue(goal.waitForExistence(timeout: 150), "no Find my area coach")
    XCTAssertTrue(goal.label.contains("Find my area coach"))
    goal.tap()
    XCTAssertTrue(element(app, "messageGoalStaffPage").waitForExistence(timeout: 10), "no staff page link")

    let fields = app.textFields
    let note = fields["Mention something you actually saw or read about this program."]
    let anyNote = note.exists ? note
      : app.textViews.firstMatch
    type("I watched your final.", into: anyNote, app)
    type("Akron", into: fields["The town you play in or live in"], app)
    type("OH", into: fields["For example, OH"], app)
    app.swipeUp()

    let save = app.switches["quickCommSaveHometown"]
    if tickSave {
      scroll(app, to: save)
      XCTAssertTrue(save.exists, "no offer to save the hometown")
      XCTAssertEqual(save.value as? String, "0", "off by default")
      save.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
      XCTAssertEqual(save.value as? String, "1")
    }
    app.buttons["quickCommCompleteInfoContinue"].tap()
    XCTAssertTrue(element(app, "replyNote").waitForExistence(timeout: 20), "no preview")
  }

  @MainActor
  func test_athleteAsksWhoRecruitsTheirArea_andSeesWhatNoReplyCanMean() {
    let app = launch("message")
    writeQuestion(app, tickSave: true)

    XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "recruits Akron, OH?"))
      .firstMatch.exists)
    XCTAssertTrue(element(app, "replyNote").label.contains("until Aug 1, 2027"))
    XCTAssertFalse(element(app, "parentSenderNote").exists)
    XCTAssertFalse(element(app, "openingTip").exists, "it opens with the program")
    XCTAssertFalse(element(app, "quickCommHometownNotice").exists)
  }

  @MainActor
  func test_failedHometownSave_isSaid_andTheMessageCanStillBeSent() {
    let app = launch("message-save-fails")
    writeQuestion(app, tickSave: true)

    let notice = element(app, "quickCommHometownNotice")
    XCTAssertTrue(notice.waitForExistence(timeout: 10))
    XCTAssertEqual(notice.label, "Couldn't save your hometown. You can still use it in this message.")
    let send = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "send")).firstMatch
    XCTAssertTrue(send.isEnabled, "the failed save must not hold the message")
  }

  @MainActor
  func test_parent_seesTheParentNote_andNoHometownSave() {
    let app = launch("message-parent")
    let goal = element(app, "messageGoal-intro")
    XCTAssertTrue(goal.waitForExistence(timeout: 150))
    goal.tap()

    let note = element(app, "parentSenderNote")
    XCTAssertTrue(note.waitForExistence(timeout: 20), "no parent note")
    XCTAssertTrue(note.label.contains("ask"))
    XCTAssertFalse(app.switches["quickCommSaveHometown"].exists)
  }

  @MainActor
  func test_editedFirstEmail_showsADismissibleOpeningTip() {
    let app = launch("message")
    let own = app.buttons["messageGoalOwn"]
    XCTAssertTrue(own.waitForExistence(timeout: 150))
    own.tap()
    let body = app.textViews.firstMatch
    XCTAssertTrue(body.waitForExistence(timeout: 10))
    body.tap()
    body.typeText("My name is Sam Rivera.")

    let tip = element(app, "openingTip")
    XCTAssertTrue(tip.waitForExistence(timeout: 10), "no opening tip")
    XCTAssertTrue(tip.label.contains("something specific about this program"))
    app.buttons["openingTipDismiss"].tap()
    XCTAssertTrue(tip.waitForNonExistence(timeout: 5))
    XCTAssertTrue(element(app, "replyNote").exists)
  }

  @MainActor
  func test_schoolCard_savesTheCoach_andClearsThem() {
    let app = launch("card")
    let save = app.buttons["areaCoachSave"]
    XCTAssertTrue(save.waitForExistence(timeout: 150), "no card")
    XCTAssertTrue(app.staticTexts["Who recruits your area"].exists)
    XCTAssertTrue(element(app, "areaCoachStaffPage").exists)
    XCTAssertTrue(app.buttons["areaCoachAsk"].waitForExistence(timeout: 10), "no offer to ask")
    save.tap()

    app.buttons["areaCoachSheetSave"].tap()
    XCTAssertTrue(app.staticTexts["Choose a coach, or add a new one."].waitForExistence(timeout: 10))
    app.buttons["areaCoachChoice-c1"].tap()
    app.buttons["areaCoachSheetSave"].tap()

    let name = app.buttons["areaCoachName"]
    XCTAssertTrue(name.waitForExistence(timeout: 10), "nothing saved")
    XCTAssertEqual(name.label, "Jordan Delgado recruits your area.")
    XCTAssertTrue(app.buttons["areaCoachChange"].exists)
    app.buttons["areaCoachClear"].tap()
    XCTAssertTrue(save.waitForExistence(timeout: 10), "not cleared")
  }

  @MainActor
  func test_schoolCard_readOnlyPlan_showsTheNotice_notTheForm() {
    let app = launch("card-read-only")
    let save = app.buttons["areaCoachSave"]
    XCTAssertTrue(save.waitForExistence(timeout: 150), "no card")
    save.tap()
    XCTAssertTrue(app.alerts["Read-only plan"].waitForExistence(timeout: 10), "no notice")
    XCTAssertFalse(app.buttons["areaCoachSheetSave"].exists)
  }

  @MainActor
  func test_coachPage_marksAndClearsTheAreaCoach() {
    let app = launch("coach")
    let mark = app.buttons["Mark as my area coach"]
    XCTAssertTrue(mark.waitForExistence(timeout: 150), "no button")
    // The made-up coach page can't load its history.
    let alert = app.alerts.firstMatch
    if alert.waitForExistence(timeout: 10) { alert.buttons.firstMatch.tap() }
    scroll(app, to: mark)
    XCTAssertFalse(element(app, "areaCoachBadge").exists)
    mark.tap()
    app.buttons["areaCoachSheetSave"].tap()

    let clear = app.buttons["Clear area coach"]
    XCTAssertTrue(clear.waitForExistence(timeout: 10), "not marked")
    XCTAssertTrue(app.staticTexts["Recruits my area"].exists)
    clear.tap()
    XCTAssertTrue(mark.waitForExistence(timeout: 10), "not cleared")
    XCTAssertFalse(app.staticTexts["Recruits my area"].exists)
  }
}
