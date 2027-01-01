import XCTest

/// ios#1061: the notes beside a message and an event, and "Recruiting periods explained". Runs on the Debug-only
/// `--period-note-gallery` screens, which drive the real screens on fixed days with no backend reachable.
final class PeriodNoteUITests: XCTestCase {
  private let shutdownNote = "Coaches at this school can't call, text or email you back through Dec 27, 2026. "
    + "Save your message as a draft in your email app, and send it after that."
  private let visitNote = "This school has a dead period from Jan 7 to Jan 10. Coaches can't talk with you in "
    + "person then, so check the date with the school. Rules change. Confirm with the NCAA or the school."

  private func launch(_ scenario: String, extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    // Nothing here needs a backend, and none may be reached.
    app.launchEnvironment["SUPABASE_URL"] = "http://127.0.0.1:9"
    app.launchArguments += ["--period-note-gallery", scenario] + extra
    app.launch()
    return app
  }

  private func note(_ app: XCUIApplication) -> XCUIElement {
    app.staticTexts.matching(identifier: "periodNote").firstMatch
  }

  private func scroll(_ app: XCUIApplication, to element: XCUIElement) {
    for _ in 0..<12 where !element.isHittable {
      app.swipeUp()
    }
  }

  /// Through "Write my own" to the preview, where the send button is.
  private func writeToPreview(_ app: XCUIApplication) {
    let writeOwn = app.buttons["messageGoalOwn"]
    XCTAssertTrue(writeOwn.waitForExistence(timeout: 150))
    writeOwn.tap()
    let editor = app.textViews.firstMatch
    XCTAssertTrue(editor.waitForExistence(timeout: 10))
    editor.tap()
    editor.typeText("Hello Coach, here is my fall schedule.")
    app.buttons["quickCommEditContinue"].tap()
  }

  @MainActor
  func test_writingInAShutdown_saysToSaveADraft_andSendingStaysOn() {
    let app = launch("message")

    XCTAssertTrue(note(app).waitForExistence(timeout: 20))
    XCTAssertEqual(note(app).label, shutdownNote)

    writeToPreview(app)

    XCTAssertTrue(app.buttons["quickCommEditMessage"].waitForExistence(timeout: 10))
    XCTAssertEqual(note(app).label, shutdownNote)
    let send = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'email'")).firstMatch
    XCTAssertTrue(send.waitForExistence(timeout: 5))
    XCTAssertTrue(send.isEnabled, "a period never blocks sending")
  }

  @MainActor
  func test_writingInADeadPeriod_saysMessagesAreStillAllowed() {
    let app = launch("message-dead")

    XCTAssertTrue(note(app).waitForExistence(timeout: 20))
    XCTAssertTrue(note(app).label.contains("the NCAA still allows messages"), note(app).label)
  }

  @MainActor
  func test_whenTheDetailsCannotLoad_thereIsNoNote_andWritingStillWorks() {
    let app = launch("message-failure")

    writeToPreview(app)

    XCTAssertTrue(app.buttons["quickCommEditMessage"].waitForExistence(timeout: 10))
    XCTAssertFalse(note(app).exists)
  }

  @MainActor
  func test_addingAVisitInADeadPeriod_showsTheNote_andTheExplainerOpensAndCloses() {
    let app = launch("create-event")

    let banner = note(app)
    XCTAssertTrue(app.navigationBars["Add new event"].waitForExistence(timeout: 20))
    scroll(app, to: banner)
    XCTAssertTrue(banner.waitForExistence(timeout: 5))
    XCTAssertEqual(banner.label, visitNote)
    XCTAssertTrue(app.buttons["Create event"].isEnabled, "a period never blocks saving")

    let link = app.buttons["See what each period means"]
    scroll(app, to: link)
    link.tap()

    XCTAssertTrue(app.navigationBars["Recruiting periods explained"].waitForExistence(timeout: 10))
    let dead = app.descendants(matching: .any).matching(
      NSPredicate(format: "label == %@", "Dead period. Call, text, email or DM you: Yes")).firstMatch
    XCTAssertTrue(dead.waitForExistence(timeout: 5))
    app.navigationBars.buttons["Done"].tap()
    XCTAssertTrue(app.navigationBars["Add new event"].waitForExistence(timeout: 10))
  }

  @MainActor
  func test_addingAVisit_whenTheDetailsCannotLoad_showsNoNote() {
    let app = launch("create-event-failure")

    XCTAssertTrue(app.navigationBars["Add new event"].waitForExistence(timeout: 20))
    XCTAssertFalse(note(app).waitForExistence(timeout: 3))
    XCTAssertTrue(app.buttons["Create event"].isEnabled)
  }

  @MainActor
  func test_editingAVisitInADeadPeriod_showsTheNote_andSaveStaysOn() {
    let app = launch("edit-event")

    XCTAssertTrue(app.navigationBars["Edit event"].waitForExistence(timeout: 20))
    let banner = note(app)
    scroll(app, to: banner)
    XCTAssertTrue(banner.waitForExistence(timeout: 5))
    XCTAssertEqual(banner.label, visitNote)
    XCTAssertTrue(app.navigationBars.buttons["Save"].isEnabled)
  }
}
