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
