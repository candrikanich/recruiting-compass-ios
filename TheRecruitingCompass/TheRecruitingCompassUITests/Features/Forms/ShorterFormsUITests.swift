import XCTest

/// The folded "More details" section (ios#894), driven through the Debug-only `--forms-gallery`: the real forms with no
/// family loaded, so no backend or sign-in is needed and every save is refused.
final class ShorterFormsUITests: XCTestCase {
  private var app: XCUIApplication!
  private var toggle: XCUIElement { app.buttons["more-details-toggle"] }

  override func setUpWithError() throws { continueAfterFailure = false }

  private func open(_ form: String, largestText: Bool = false) {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--forms-gallery")
    if largestText {
      app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }
    app.launch()
    let link = app.buttons[form]
    XCTAssertTrue(link.waitForExistence(timeout: 15))
    link.tap()
  }

  private func capture(_ name: String) {
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }

  private func scroll(to element: XCUIElement, up: Bool = false) {
    for _ in 0..<12 where !(element.exists && element.isHittable) {
      if up { app.swipeDown(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
    }
  }

  /// Drags up the form's margin: a swipe through the middle can land in the notes box, which scrolls on its own.
  private func scrollByTheMargin(to element: XCUIElement) {
    for _ in 0..<12 where !(element.exists && element.isHittable) {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.45))
        .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.2)))
    }
  }

  private func waitForKeyboardFocus(_ field: XCUIElement) -> Bool {
    let focused = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == true AND hasKeyboardFocus == true"), object: field)
    return XCTWaiter.wait(for: [focused], timeout: 5) == .completed
  }

  @MainActor
  func testEvent_badLinkInFoldedSection_opensAndMovesToIt_andKeepsWhatWasTyped() {
    open("Event")
    let screen = CreateEventScreenObject(app: app)
    screen.selectEventType("Camp")
    screen.fillEventName("Summer camp")
    screen.dismissKeyboard()
    scroll(to: toggle)
    XCTAssertEqual(toggle.value as? String, "Collapsed")
    capture("event-folded")

    toggle.tap()
    XCTAssertEqual(toggle.value as? String, "Expanded")
    let link = app.textFields["event-url-field"]
    scroll(to: link)
    // On a short phone the field counts as hittable while the buttons at the bottom still cover it.
    for _ in 0..<6 where link.frame.maxY > app.buttons["create-event-button"].frame.minY { app.swipeUp(velocity: .slow) }
    capture("event-open")
    link.tap()
    link.typeText("example.com/camp\n")
    scroll(to: toggle, up: true)
    toggle.tap()
    XCTAssertTrue(link.waitForNonExistence(timeout: 3))

    app.buttons["create-event-button"].tap()

    XCTAssertTrue(waitForKeyboardFocus(link), "a refused link should be opened and focused")
    XCTAssertEqual(link.value as? String, "example.com/camp")
    let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Error: Please enter a valid URL'")).firstMatch
    let isClear = NSPredicate { [app] _, _ in
      message.exists && message.frame.minY >= link.frame.maxY - 1
        && message.frame.maxY <= app!.buttons["create-event-button"].frame.minY
    }
    expectation(for: isClear, evaluatedWith: nil)
    waitForExpectations(timeout: 5)
    capture("event-bad-link")
  }

  @MainActor
  func testSchool_opensAsASheet_andFoldedErrorIsRevealed() {
    open("School")
    let screen = AddSchoolScreenObject(app: app)
    XCTAssertTrue(screen.waitForScreenToLoad())
    capture("school-folded")
    screen.nameTextField.tap()
    screen.nameTextField.typeText("Forms College\n")
    screen.fillWebsite("not a url")
    scroll(to: toggle, up: true)
    toggle.tap()
    XCTAssertTrue(screen.websiteTextField.waitForNonExistence(timeout: 3))
    capture("school-filled-in-note")

    scroll(to: screen.addSchoolButton)
    screen.addSchoolButton.tap()

    XCTAssertTrue(waitForKeyboardFocus(screen.websiteTextField), "a refused website should be opened and focused")
    XCTAssertEqual(screen.websiteTextField.value as? String, "not a url")
    capture("school-bad-website")

    app.swipeDown(velocity: .fast)
    XCTAssertTrue(screen.navigationTitle.exists, "a swipe must not throw away a filled-in form")
    screen.tapCancelButton()
    XCTAssertTrue(screen.navigationTitle.waitForNonExistence(timeout: 5))
  }

  @MainActor
  func testSchool_refusedSaveWithMoreDetailsOpen_movesToTheField_andCorrectingItEnablesAdd() {
    open("School")
    let screen = AddSchoolScreenObject(app: app)
    XCTAssertTrue(screen.waitForScreenToLoad())
    screen.nameTextField.tap()
    screen.nameTextField.typeText("Forms College\n")
    screen.fillWebsite("not a url")
    // Leave the website without pressing Return, so nothing has checked it yet; then put the keyboard away.
    scroll(to: screen.nameTextField, up: true)
    screen.nameTextField.tap()
    XCTAssertTrue(waitForKeyboardFocus(screen.nameTextField))
    screen.nameTextField.typeText("\n")
    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))

    scrollByTheMargin(to: screen.addSchoolButton)
    screen.addSchoolButton.tap()

    let website = screen.websiteTextField
    XCTAssertTrue(waitForKeyboardFocus(website), "a refused website should be focused when already open")
    XCTAssertTrue(website.isHittable, "and on screen")
    XCTAssertFalse(screen.addSchoolButton.exists && screen.addSchoolButton.isEnabled)
    capture("school-open-bad-website")

    website.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 9) + "example.edu")
    // A tap would leave the field, which is what must not be needed.
    scrollByTheMargin(to: screen.addSchoolButton)
    XCTAssertTrue(screen.addSchoolButton.isEnabled, "correcting the field enables Add straight away")
  }

  @MainActor
  func testCoach_foldedErrorIsRevealed() {
    open("Coach")
    XCTAssertTrue(toggle.waitForExistence(timeout: 5))
    let instagram = app.otherElements.matching(NSPredicate(format: "label BEGINSWITH 'Instagram handle'"))
      .firstMatch.textFields.firstMatch
    XCTAssertFalse(instagram.exists)
    capture("coach-folded")
    let refuse = app.buttons["Refuse the Instagram handle"]
    // A row measured too short cuts the toggle off, though it still exists.
    XCTAssertLessThanOrEqual(toggle.frame.maxY, refuse.frame.minY, "The next row covers More details")
    scroll(to: refuse)
    refuse.tap()
    XCTAssertTrue(waitForKeyboardFocus(instagram))
    capture("coach-error")
  }

  @MainActor
  func testLargestText_togglesStayReadable() {
    open("Event", largestText: true)
    // The buttons fill the lower half at this size, so drag inside the form itself.
    for _ in 0..<12 where !(toggle.exists && toggle.isHittable) {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
    }
    XCTAssertTrue(toggle.isHittable)
    capture("event-largest-text")
  }
}
