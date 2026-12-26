import XCTest

final class CreateEventScreenObject {
  private let app: XCUIApplication
  /// Remembered, because the toggle's row stops existing once it's scrolled away.
  private var hasShownMoreDetails = false

  init(app: XCUIApplication) {
    self.app = app
  }

  // MARK: - Navigation Elements

  var navigationTitle: XCUIElement {
    app.navigationBars["Add new event"]
  }

  var cancelButton: XCUIElement {
    app.buttons["cancel-button"]
  }

  // MARK: - Form Container

  /// The scrollable Form. Matched as a collection view so the query stays unique even if SwiftUI
  /// passes the identifier down to rows that have none of their own.
  var formContainer: XCUIElement {
    app.collectionViews["create-event-form"]
  }

  // MARK: - Event Info Section

  // Menu-style pickers in a Form are exposed as buttons that open a menu, not as picker wheels.
  var eventTypePicker: XCUIElement {
    app.buttons["event-type-picker"]
  }

  var eventNameField: XCUIElement {
    app.textFields["event-name-field"]
  }

  var schoolPicker: XCUIElement {
    app.buttons["school-picker"]
  }

  // MARK: - Date & Time Section

  var startDatePicker: XCUIElement {
    app.datePickers["start-date-picker"]
  }

  var endDatePicker: XCUIElement {
    app.datePickers["end-date-picker"]
  }

  var startTimePicker: XCUIElement {
    app.datePickers["start-time-picker"]
  }

  var endTimePicker: XCUIElement {
    app.datePickers["end-time-picker"]
  }

  // MARK: - Location Section

  var addressField: XCUIElement {
    app.textFields["event-address-field"]
  }

  var cityField: XCUIElement {
    app.textFields["event-city-field"]
  }

  var stateField: XCUIElement {
    app.textFields["event-state-field"]
  }

  var getDirectionsButton: XCUIElement {
    app.buttons["get-directions-button"]
  }

  // MARK: - Action Buttons

  var createEventButton: XCUIElement {
    app.buttons["create-event-button"]
  }

  /// "Required to create: …" under the Create Event button; absent once the form is complete.
  var requiredHint: XCUIElement {
    app.staticTexts["create-event-required-hint"]
  }

  var creatingButton: XCUIElement {
    app.buttons["Creating..."]
  }

  // MARK: - Modal Elements

  var otherSchoolModal: XCUIElement {
    app.otherElements["other-school-modal"]
  }

  var addSchoolModal: XCUIElement {
    app.otherElements["add-school-modal"]
  }

  var newSchoolNameField: XCUIElement {
    app.textFields["new-school-name-field"]
  }

  var newSchoolLocationField: XCUIElement {
    app.textFields["new-school-location-field"]
  }

  var saveSchoolButton: XCUIElement {
    app.buttons["save-school-button"]
  }

  // MARK: - Discard Changes Dialog

  var discardChangesDialog: XCUIElement {
    app.alerts["Discard changes?"]
  }

  var discardButton: XCUIElement {
    app.alerts.buttons["Discard"]
  }

  var keepEditingButton: XCUIElement {
    app.alerts.buttons["Keep editing"]
  }

  // MARK: - Error Alert

  var errorAlert: XCUIElement {
    app.alerts.firstMatch
  }

  // MARK: - Helper Methods - Navigation

  func navigateToCreateEvent() {
    let dashboard = app.navigationBars["Home"]
    _ = dashboard.waitForExistence(timeout: 10)

    if app.tabBars.buttons["More"].exists {
      app.tabBars.buttons["More"].tap()
      if app.cells.buttons["Calendar"].waitForExistence(timeout: 3) {
        app.cells.buttons["Calendar"].tap()
      }
    }

    let eventsList = app.navigationBars["Calendar"]
    _ = eventsList.waitForExistence(timeout: 5)

    let addButton = app.navigationBars.buttons["Add to calendar"]
    if addButton.waitForExistence(timeout: 5) {
      addButton.tap()
      app.buttons["Add event"].firstMatch.tap()
    }

    _ = navigationTitle.waitForExistence(timeout: 5)
  }

  func waitForScreenToLoad(timeout: TimeInterval = 10) -> Bool {
    return navigationTitle.waitForExistence(timeout: timeout)
  }

  // MARK: - Helper Methods - Form Input

  var moreDetailsToggle: XCUIElement {
    app.buttons["more-details-toggle"]
  }

  /// End dates and everything after them are folded until this is opened.
  func showMoreDetails() {
    guard !hasShownMoreDetails else { return }
    scrollToElement(moreDetailsToggle)
    moreDetailsToggle.tap()
    hasShownMoreDetails = true
  }

  func selectEventType(_ type: String) {
    selectMenuOption(type, in: eventTypePicker)
  }

  /// Opens a menu-style picker and taps one of its options.
  func selectMenuOption(_ option: String, in picker: XCUIElement) {
    picker.tap()
    let item = app.buttons[option].firstMatch
    if item.waitForExistence(timeout: 3) {
      item.tap()
    }
  }

  func fillEventName(_ name: String) {
    eventNameField.tap()
    eventNameField.typeText(name)
  }

  func selectSchoolOption(_ option: String) {
    selectMenuOption(option, in: schoolPicker)
  }

  func fillAddress(_ address: String) {
    showMoreDetails()
    scrollToElement(addressField)
    addressField.tap()
    addressField.typeText(address)
  }

  func fillCity(_ city: String) {
    showMoreDetails()
    scrollToElement(cityField)
    cityField.tap()
    cityField.typeText(city)
  }

  func fillState(_ state: String) {
    showMoreDetails()
    scrollToElement(stateField)
    stateField.tap()
    stateField.typeText(state)
  }

  // MARK: - Helper Methods - Dates & Times

  /// Turns on a Form toggle. Only the inner switch responds to taps; the outer row element
  /// (label plus switch) reports the value but a tap on it doesn't toggle.
  func turnOn(_ toggleLabel: String) {
    let toggle = app.switches[toggleLabel]
    scrollToElement(toggle)
    guard (toggle.value as? String) != "1" else { return }
    toggle.switches.firstMatch.tap()
  }

  /// The date or time a compact picker shows, e.g. "Dec 12, 2026" or "3:00 PM".
  /// The picker's own value is empty; its inner button carries the text.
  func displayedValue(of picker: XCUIElement) -> String {
    (picker.buttons.firstMatch.value as? String) ?? ""
  }

  /// Opens a compact time picker and moves its hour wheel to the next hour.
  /// The wheel is driven by value, not by tapping or swiping coordinates: XCUITest reports
  /// stale frames for elements inside the picker's popover.
  func advanceHourByOne(in picker: XCUIElement) {
    scrollToElement(picker)
    picker.tap()
    let hourWheel = app.pickerWheels.element(boundBy: 0)
    guard hourWheel.waitForExistence(timeout: 3),
          let current = hourWheel.value as? String,
          let hour = Int(current.prefix { $0.isNumber }) else { return }
    hourWheel.adjust(toPickerWheelValue: "\(hour % 12 + 1)")
    dismissPopover()
  }

  /// Taps the navigation bar to close an open date or time popover.
  func dismissPopover() {
    navigationTitle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
  }

  // MARK: - Helper Methods - Submission

  func submitForm() {
    scrollToElement(createEventButton)
    createEventButton.tap()
  }

  func waitForSubmissionToComplete(timeout: TimeInterval = 10) -> Bool {
    if creatingButton.waitForExistence(timeout: 2) {
      let predicate = NSPredicate(format: "exists == false")
      let expectation = XCTNSPredicateExpectation(predicate: predicate, object: creatingButton)
      let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
      return result == .completed
    }
    return true
  }

  // MARK: - Helper Methods - Keyboard & Scroll

  /// Uses the keyboard's Return key. Tapping the screen centre would land on the bottom bar's
  /// Create Event button and submit the form.
  func dismissKeyboard() {
    let keyboard = app.keyboards.firstMatch
    guard keyboard.exists else { return }
    let returnKey = keyboard.buttons.matching(
      NSPredicate(format: "label IN[c] {'return', 'done', 'next'}")
    ).firstMatch
    if returnKey.exists { returnKey.tap() }
  }

  /// Form rows are built lazily, so an off-screen field doesn't exist until it's scrolled into view.
  /// Swipes the form itself: with the keyboard up, a swipe at the screen centre lands on the
  /// bottom bar or the keyboard and doesn't scroll.
  func scrollToElement(_ element: XCUIElement, maxSwipes: Int = 10) {
    var swipeCount = 0
    while !(element.exists && element.isHittable) && swipeCount < maxSwipes {
      dismissKeyboard()
      formContainer.swipeUp(velocity: .slow)
      swipeCount += 1
    }
  }

  func scrollToBottom(swipes: Int = 5) {
    for _ in 0..<swipes {
      app.swipeUp()
    }
  }
}
