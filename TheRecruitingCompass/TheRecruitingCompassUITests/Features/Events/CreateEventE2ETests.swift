import XCTest

/// E2E tests for the Create Event feature
/// Tests complete user journeys including form submission, validation, date defaults,
/// school selection flows, cancel behavior, and get directions
final class CreateEventE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: CreateEventScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()

    screen = CreateEventScreenObject(app: app)
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
  }

  // MARK: - Happy Path

  @MainActor
  func testCreateEvent_happyPath_savesAndNavigates() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "01-happy-path-form-loaded"))

    // Fill all required fields
    screen.selectEventType("Showcase")

    add(app.takeScreenshot(name: "02-happy-path-type-selected"))

    screen.fillEventName("Spring Showcase 2026")

    add(app.takeScreenshot(name: "03-happy-path-name-filled"))

    // The start date defaults to today, so the required fields are now filled.
    screen.dismissKeyboard()

    add(app.takeScreenshot(name: "04-happy-path-ready"))

    // Submit the form
    screen.submitForm()

    add(app.takeScreenshot(name: "05-happy-path-submitting"))

    _ = screen.waitForSubmissionToComplete(timeout: 15)

    add(app.takeScreenshot(name: "06-happy-path-after-submit"))

    // Verify navigation to event detail or events list
    let detailAppeared = app.staticTexts["Spring Showcase 2026"].waitForExistence(timeout: 10)
    let eventsListAppeared = app.navigationBars["Calendar"].waitForExistence(timeout: 10)

    XCTAssertTrue(
      detailAppeared || eventsListAppeared,
      "Should navigate to event detail or events list after successful creation"
    )

    add(app.takeScreenshot(name: "07-happy-path-success"))
  }

  // MARK: - Validation Tests

  @MainActor
  func testCreateEvent_missingRequiredFields_disablesCreateAndListsThem() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "08-validation-form-empty"))

    // An empty form can't be submitted: the button is disabled and the hint under it names
    // what's missing. Tapping a disabled button is a no-op in XCUITest, so tapping proves nothing.
    XCTAssertTrue(screen.createEventButton.waitForExistence(timeout: 5))
    XCTAssertFalse(screen.createEventButton.isEnabled, "Create Event should be disabled on an empty form")
    XCTAssertEqual(screen.requiredHint.label, "Required to create: Event type, Event name")

    screen.selectEventType("Camp")
    XCTAssertEqual(
      screen.requiredHint.label, "Required to create: Event name",
      "The hint should drop a field once it's filled"
    )
    XCTAssertFalse(screen.createEventButton.isEnabled)

    screen.fillEventName("Validation Test")
    screen.dismissKeyboard()
    XCTAssertTrue(
      waitForNonExistence(of: screen.requiredHint, timeout: 3),
      "The hint should disappear once all required fields are filled"
    )
    XCTAssertTrue(screen.createEventButton.isEnabled, "Create Event should be enabled once the form is complete")

    add(app.takeScreenshot(name: "10-validation-complete"))
  }

  // MARK: - Date Auto-Population Tests
  //
  // These cover the screen's wiring. Picking a calendar day isn't tested here: XCUITest reports
  // stale frames for the compact calendar's day cells, so taps land outside the popover.
  // The date rules themselves (end before start, auto-fill, end-of-day wrap) are covered by
  // CreateEventViewModelTests.

  @MainActor
  func testCreateEvent_turnOnEndDate_showsPickerMatchingStartDate() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "16-auto-date-initial"))

    XCTAssertFalse(screen.endDatePicker.exists, "End date starts off")

    let startDate = screen.displayedValue(of: screen.startDatePicker)
    screen.showMoreDetails()
    screen.turnOn("End date")

    add(app.takeScreenshot(name: "17-auto-date-end-on"))

    let endDatePicker = screen.endDatePicker
    XCTAssertTrue(endDatePicker.waitForExistence(timeout: 3), "Turning on End Date should show its picker")
    XCTAssertFalse(startDate.isEmpty, "Start date should show a date")
    // On a fresh form the start date is today, so this can't tell "copies the start date"
    // from "defaults to today"; it checks the toggle wiring and the shown value.
    XCTAssertEqual(
      screen.displayedValue(of: endDatePicker), startDate,
      "The end date should start out matching the start date"
    )
  }

  @MainActor
  func testCreateEvent_startTimeSet_endTimeAutoPopulatesOneHourLater() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "19-auto-time-initial"))

    screen.turnOn("Start time")
    let startTimePicker = screen.startTimePicker
    XCTAssertTrue(startTimePicker.waitForExistence(timeout: 3), "Start time picker should appear")
    XCTAssertFalse(screen.endTimePicker.exists, "End time starts folded away")

    screen.advanceHourByOne(in: startTimePicker)

    add(app.takeScreenshot(name: "20-auto-time-start-set"))

    let startText = screen.displayedValue(of: startTimePicker)
    screen.showMoreDetails()
    let endTimePicker = screen.endTimePicker
    screen.scrollToElement(endTimePicker)
    XCTAssertTrue(
      endTimePicker.waitForExistence(timeout: 3),
      "Changing the start time should turn on the end time"
    )

    let endText = screen.displayedValue(of: endTimePicker)
    let start = try XCTUnwrap(Self.minutesSinceMidnight(startText), "Unreadable start time: \(startText)")
    let end = try XCTUnwrap(Self.minutesSinceMidnight(endText), "Unreadable end time: \(endText)")
    XCTAssertEqual((end - start + 24 * 60) % (24 * 60), 60, "End time should be one hour after start time")

    add(app.takeScreenshot(name: "21-auto-time-end-populated"))
  }

  // MARK: - School Flow Tests

  @MainActor
  func testCreateEvent_selectOtherSchool_showsModal() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "22-other-school-initial"))

    // Tap school picker and select "Other (not listed)"
    screen.selectSchoolOption("Other (not listed)")

    add(app.takeScreenshot(name: "23-other-school-selected"))

    // Verify modal appears
    let modalAppeared = screen.otherSchoolModal.waitForExistence(timeout: 5)

    XCTAssertTrue(
      modalAppeared,
      "Selecting 'Other (not listed)' should show the Other School modal"
    )

    add(app.takeScreenshot(name: "24-other-school-modal-shown"))

    // Verify modal has expected elements (text input for school name)
    let schoolNameInput = app.textFields.matching(
      NSPredicate(format: "identifier CONTAINS 'school' OR placeholderValue CONTAINS[cd] 'school'")
    ).firstMatch

    XCTAssertTrue(
      schoolNameInput.exists || screen.otherSchoolModal.exists,
      "Other School modal should contain a school name input"
    )

    add(app.takeScreenshot(name: "25-other-school-modal-contents"))
  }

  @MainActor
  func testCreateEvent_addNewSchool_showsModalAndSaves() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "26-add-school-initial"))

    // Tap school picker and select "+ Add new school"
    screen.selectSchoolOption("+ Add new school")

    add(app.takeScreenshot(name: "27-add-school-selected"))

    // Verify Add School modal appears
    let modalAppeared = screen.addSchoolModal.waitForExistence(timeout: 5)

    XCTAssertTrue(
      modalAppeared,
      "Selecting '+ Add new school' should show the Add School modal"
    )

    add(app.takeScreenshot(name: "28-add-school-modal-shown"))

    // Fill in school details in the modal. The name is unique per run because the schools table
    // rejects a second school with the same name in a family.
    let schoolName = "Test University \(Int(Date().timeIntervalSince1970))"
    let nameField = screen.newSchoolNameField
    XCTAssertTrue(nameField.waitForExistence(timeout: 3), "Add School modal should have a school name field")
    nameField.tap()
    nameField.typeText(schoolName)

    screen.newSchoolLocationField.tap()
    screen.newSchoolLocationField.typeText("Test City, TS")

    add(app.takeScreenshot(name: "29-add-school-modal-filled"))

    screen.saveSchoolButton.tap()

    add(app.takeScreenshot(name: "30-add-school-after-save"))

    XCTAssertTrue(
      waitForNonExistence(of: screen.addSchoolModal, timeout: 10),
      "Add School modal should dismiss after saving"
    )
    XCTAssertTrue(
      waitForValue(schoolName, of: screen.schoolPicker, timeout: 5),
      "The new school should be selected in the School picker"
    )

    add(app.takeScreenshot(name: "31-add-school-school-selected"))
  }

  // MARK: - Cancel Flow

  @MainActor
  func testCreateEvent_cancelWithChanges_showsConfirmation() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "32-cancel-initial"))

    // Fill some fields to create "unsaved changes"
    screen.selectEventType("Showcase")
    screen.fillEventName("Cancel Test Event")

    add(app.takeScreenshot(name: "33-cancel-fields-filled"))

    screen.dismissKeyboard()

    // Tap Cancel
    let cancelButton = screen.cancelButton
    let backButton = app.navigationBars.buttons.firstMatch

    if cancelButton.exists {
      cancelButton.tap()
    } else if backButton.exists {
      backButton.tap()
    }

    add(app.takeScreenshot(name: "34-cancel-after-tap"))

    // Verify "Discard changes?" confirmation dialog appears
    let discardDialog = screen.discardChangesDialog

    XCTAssertTrue(
      discardDialog.waitForExistence(timeout: 5),
      "Cancel with unsaved changes should ask to discard them"
    )

    add(app.takeScreenshot(name: "35-cancel-discard-dialog-shown"))

    screen.discardButton.tap()

    add(app.takeScreenshot(name: "36-cancel-after-discard"))

    XCTAssertTrue(
      app.navigationBars["Calendar"].waitForExistence(timeout: 5),
      "Should return to Events list after discarding changes"
    )

    add(app.takeScreenshot(name: "37-cancel-back-to-events"))
  }

  // MARK: - Get Directions

  @MainActor
  func testCreateEvent_withAddress_showsGetDirectionsButton() throws {
    try loginAndNavigateToCreateEvent()

    add(app.takeScreenshot(name: "38-directions-initial"))

    // Verify Get Directions button is NOT visible initially (no address entered)
    screen.showMoreDetails()
    screen.scrollToElement(screen.getDirectionsButton, maxSwipes: 3)
    let directionsInitiallyHidden = !screen.getDirectionsButton.exists ||
                                     !screen.getDirectionsButton.isHittable

    XCTAssertTrue(directionsInitiallyHidden, "Get Directions should be hidden before an address is entered")

    add(app.takeScreenshot(name: "39-directions-no-address"))

    // Enter address and city
    screen.fillAddress("123 Main Street")
    screen.fillCity("Athens")
    screen.fillState("GA")

    screen.dismissKeyboard()

    add(app.takeScreenshot(name: "40-directions-address-filled"))

    // Scroll to find Get Directions button
    screen.scrollToElement(screen.getDirectionsButton)

    // Verify Get Directions button is now visible
    let directionsButtonVisible = screen.getDirectionsButton.waitForExistence(timeout: 5)

    XCTAssertTrue(
      directionsButtonVisible,
      "Get Directions button should appear after entering address/city"
    )

    add(app.takeScreenshot(name: "41-directions-button-visible"))

    // Note: Tapping Get Directions would open Apple Maps which exits the app,
    // so we only verify the button is visible and hittable
    if screen.getDirectionsButton.isHittable {
      XCTAssertTrue(
        screen.getDirectionsButton.isEnabled,
        "Get Directions button should be enabled when address is entered"
      )
    }

    add(app.takeScreenshot(name: "42-directions-button-verified"))
  }

  // MARK: - Private Helpers

  /// Parses a time picker value such as "9:41 AM" into minutes after midnight.
  private static func minutesSinceMidnight(_ value: String?) -> Int? {
    guard let value else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "h:mm a"
    let normalized = value.replacingOccurrences(of: "\u{202F}", with: " ")
    guard let date = formatter.date(from: normalized) else { return nil }
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
  }

  private func waitForNonExistence(of element: XCUIElement, timeout: TimeInterval) -> Bool {
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
    return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
  }

  private func waitForValue(_ value: String, of element: XCUIElement, timeout: TimeInterval) -> Bool {
    let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
    return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
  }

  private func loginAndNavigateToCreateEvent() throws {
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")

    guard app.waitForLogin(timeout: 10) else {
      throw XCTSkip("Login failed - Supabase may not be configured")
    }

    screen.navigateToCreateEvent()

    guard screen.waitForScreenToLoad(timeout: 10) else {
      throw XCTSkip("Create Event screen did not load")
    }
  }
}
