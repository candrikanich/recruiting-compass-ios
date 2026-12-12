import XCTest

/// Create Event's menu pickers keep a descriptive VoiceOver label ("School, optional"), which
/// replaces the label SwiftUI would otherwise derive from the selection. Each picker must expose
/// its current choice as the accessibility value, or VoiceOver users never hear what they picked.
final class CreateEventPickerAccessibilityE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: CreateEventScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false
    executionTimeAllowance = 300

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
    screen = CreateEventScreenObject(app: app)

    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    XCTAssertTrue(app.waitForLogin(timeout: 30), "Login failed against the local E2E stack")
    screen.navigateToCreateEvent()
    XCTAssertTrue(screen.waitForScreenToLoad(), "Create Event did not open")
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
  }

  @MainActor
  func testSchoolPicker_announcesTheChosenSchool() throws {
    XCTAssertTrue(screen.schoolPicker.waitForExistence(timeout: 5), "School picker not found")
    XCTAssertEqual(screen.schoolPicker.value as? String, "None selected")

    screen.selectMenuOption("Duke University", in: screen.schoolPicker)

    XCTAssertTrue(
      waitForValue("Duke University", of: screen.schoolPicker),
      "School picker should announce the chosen school, got \(String(describing: screen.schoolPicker.value))"
    )
  }

  @MainActor
  func testEventTypePicker_announcesTheChosenType() throws {
    XCTAssertTrue(screen.eventTypePicker.waitForExistence(timeout: 5), "Event type picker not found")

    screen.selectMenuOption("Camp", in: screen.eventTypePicker)

    XCTAssertTrue(
      waitForValue("Camp", of: screen.eventTypePicker),
      "Event type picker should announce the chosen type, got \(String(describing: screen.eventTypePicker.value))"
    )
  }

  private func waitForValue(_ expected: String, of element: XCUIElement) -> Bool {
    let predicate = NSPredicate(format: "value == %@", expected)
    let result = XCTWaiter().wait(
      for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
      timeout: 5
    )
    return result == .completed
  }
}
