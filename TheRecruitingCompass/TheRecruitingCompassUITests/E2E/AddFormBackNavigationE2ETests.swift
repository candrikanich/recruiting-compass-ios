import XCTest

/// Saving from an add form opens the new item's detail in place of the form, so Back from that
/// detail returns to the list the form was opened from, never to an emptied add form.
final class AddFormBackNavigationE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var schoolScreen: AddSchoolScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false
    executionTimeAllowance = 300

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
    schoolScreen = AddSchoolScreenObject(app: app)

    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    XCTAssertTrue(app.waitForLogin(timeout: 30), "Login failed against the local E2E stack")
  }

  override func tearDownWithError() throws {
    app = nil
    schoolScreen = nil
  }

  @MainActor
  func testAddCoach_backFromNewCoachDetail_returnsToCoachesList() throws {
    XCTAssertTrue(MainTabNavigator(app: app).goTo(.coaches), "Coaches tab not reached")
    XCTAssertTrue(app.navigationBars["Coaches"].waitForExistence(timeout: 10), "Coaches list did not open")
    tap(app.navigationBars.buttons["Add new coach"], "Add new coach")
    XCTAssertTrue(app.navigationBars["Add Coach"].waitForExistence(timeout: 10), "Add Coach did not open")

    choose("Duke University", in: "School")
    choose("Head Coach", in: "Role")
    fill("e.g., John", with: "Backnav")
    fill("e.g., Smith", with: "Coach\(Int(Date().timeIntervalSince1970))")
    dismissKeyboard()

    let submit = app.buttons["Add Coach"]
    for _ in 0..<6 where !(submit.exists && submit.isHittable) { app.swipeUp() }
    XCTAssertTrue(submit.isEnabled, "A filled Add Coach form should enable its primary button")
    let formShot = XCTAttachment(screenshot: app.screenshot())
    formShot.name = "add-coach-filled-form"
    formShot.lifetime = .keepAlways
    add(formShot)
    tap(submit, "Add Coach submit")

    XCTAssertTrue(app.navigationBars["Coach Details"].waitForExistence(timeout: 20),
                  "Saving should open the new coach's detail")
    tapBack(from: "Coach Details")

    XCTAssertTrue(app.navigationBars["Coaches"].waitForExistence(timeout: 10),
                  "Back from the new coach's detail should return to the Coaches list")
    XCTAssertFalse(app.navigationBars["Add Coach"].exists, "Back must not land on the Add Coach form")
  }

  @MainActor
  func testAddSchool_backFromNewSchoolDetail_returnsToSchoolsList() throws {
    XCTAssertTrue(schoolScreen.navigateToAddSchoolFromDashboard())
    saveSchool(named: "Backnav University \(Int(Date().timeIntervalSince1970))")

    XCTAssertTrue(app.navigationBars["School Details"].waitForExistence(timeout: 20),
                  "Saving should open the new school's detail")
    tapBack(from: "School Details")

    XCTAssertTrue(app.navigationBars["Schools"].waitForExistence(timeout: 10),
                  "Back from the new school's detail should return to the Schools list")
    XCTAssertFalse(schoolScreen.navigationTitle.exists, "Back must not land on the Add School form")
  }

  /// "Proceed Anyway" on the duplicate dialog is a second save path; it must replace the form too.
  /// A website-domain match is used because an exact name match is also refused by the database.
  @MainActor
  func testAddSchool_duplicateProceedAnyway_backReturnsToSchoolsList() throws {
    let stamp = Int(Date().timeIntervalSince1970)
    let website = "https://backnav\(stamp).example.edu"
    XCTAssertTrue(schoolScreen.navigateToAddSchoolFromDashboard())
    saveSchool(named: "Backnav Original \(stamp)", website: website)
    XCTAssertTrue(app.navigationBars["School Details"].waitForExistence(timeout: 20),
                  "Saving the first school should open its detail")
    tapBack(from: "School Details")
    XCTAssertTrue(app.navigationBars["Schools"].waitForExistence(timeout: 10), "Back should reach the Schools list")

    tap(app.navigationBars.buttons["Add new school"], "Add new school")
    XCTAssertTrue(schoolScreen.waitForScreenToLoad(), "Add School did not open")
    saveSchool(named: "Backnav Copy \(stamp)", website: website)

    tap(app.buttons["Proceed Anyway"], "Proceed Anyway", timeout: 15)

    XCTAssertTrue(app.navigationBars["School Details"].waitForExistence(timeout: 20),
                  "Proceeding should open the new school's detail. Alerts: \(app.alerts.debugDescription)")
    tapBack(from: "School Details")

    XCTAssertTrue(app.navigationBars["Schools"].waitForExistence(timeout: 10),
                  "Back from the duplicate school's detail should return to the Schools list")
    XCTAssertFalse(schoolScreen.navigationTitle.exists, "Back must not land on the Add School form")
  }

  /// From a school's detail, Add Coach opens as a sheet; saving closes it and the new coach is
  /// listed on that school, like the web school page's inline add-coach form.
  @MainActor
  func testAddCoach_fromSchoolDetail_savingClosesSheetAndListsCoach() throws {
    XCTAssertTrue(MainTabNavigator(app: app).goTo(.schools), "Schools tab not reached")
    XCTAssertTrue(app.navigationBars["Schools"].waitForExistence(timeout: 10), "Schools list did not open")
    let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wake Forest University")).firstMatch
    for _ in 0..<8 where !(row.exists && row.isHittable) { app.swipeUp() }
    tap(row, "Wake Forest University row")
    XCTAssertTrue(app.navigationBars["School Details"].waitForExistence(timeout: 15), "School detail did not open")

    let addCoach = app.buttons["Add coach"]
    for _ in 0..<10 where !(addCoach.exists && addCoach.isHittable) { app.swipeUp() }
    tap(addCoach, "Add coach on the school's coaches panel")
    XCTAssertTrue(app.navigationBars["Add Coach"].waitForExistence(timeout: 10), "Add Coach sheet did not open")

    let lastName = "Sheet\(Int(Date().timeIntervalSince1970))"
    choose("Head Coach", in: "Role")
    fill("e.g., John", with: "Backnav")
    fill("e.g., Smith", with: lastName)
    dismissKeyboard()
    let submit = app.buttons["Add Coach"]
    for _ in 0..<6 where !(submit.exists && submit.isHittable) { app.swipeUp() }
    tap(submit, "Add Coach submit")

    XCTAssertTrue(app.navigationBars["Add Coach"].waitForNonExistence(timeout: 20),
                  "Saving should close the Add Coach sheet")
    XCTAssertTrue(app.navigationBars["School Details"].exists, "The school's detail should be showing again")
    let newCoach = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS %@", lastName)).firstMatch
    for _ in 0..<6 where !newCoach.exists { app.swipeUp() }
    XCTAssertTrue(newCoach.waitForExistence(timeout: 10), "The new coach should be listed on the school")
  }

  // MARK: - Helpers

  private func saveSchool(named name: String, website: String? = nil) {
    schoolScreen.nameTextField.tap()
    // Return ends editing, so the keyboard no longer covers the submit button.
    schoolScreen.nameTextField.typeText(name + "\n")
    if let website {
      schoolScreen.scrollToElement(schoolScreen.websiteTextField)
      schoolScreen.fillWebsite(website + "\n")
    }
    schoolScreen.scrollToElement(schoolScreen.addSchoolButton)
    XCTAssertTrue(schoolScreen.addSchoolButton.isEnabled, "Submit should be enabled once a name is entered")
    schoolScreen.addSchoolButton.tap()
  }

  /// The leading button of the detail's bar is the system Back button.
  private func tapBack(from title: String) {
    tap(app.navigationBars[title].buttons.element(boundBy: 0),
        "Back button on \(title): \(app.navigationBars[title].debugDescription)")
  }

  private func tap(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 5) {
    XCTAssertTrue(element.waitForExistence(timeout: timeout),
                  "\(what) not found. Alerts: \(app.alerts.debugDescription)")
    element.tap()
  }

  private func fill(_ placeholder: String, with text: String) {
    let field = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", placeholder)).firstMatch
    for _ in 0..<4 where !(field.exists && field.isHittable) { app.swipeUp() }
    tap(field, placeholder)
    field.typeText(text)
  }

  /// SwiftUI menu pickers render as one button whose label joins value, title and "required"
  /// ("Select School, School, required"); the inner "Select <field>" button is the reliable target.
  private func choose(_ option: String, in picker: String) {
    let inner = app.buttons["Select \(picker)"]
    let byLabel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR label CONTAINS %@",
                                                   "\(picker),", ", \(picker),")).firstMatch
    let control = inner.waitForExistence(timeout: 3) ? inner : byLabel
    for _ in 0..<4 where !(control.exists && control.isHittable) { app.swipeUp() }
    tap(control, "picker \(picker)")
    let item = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", option)).firstMatch
    if item.waitForExistence(timeout: 3) {
      item.tap()
    } else {
      XCTAssertTrue(app.pickerWheels.firstMatch.exists, "Option \(option) not found in \(picker)")
      app.pickerWheels.firstMatch.adjust(toPickerWheelValue: option)
      app.toolbars.buttons["Done"].tap()
    }
  }

  private func dismissKeyboard() {
    guard app.keyboards.firstMatch.exists else { return }
    let done = app.toolbars.buttons["Done"]
    if done.exists { done.tap() } else { app.keyboards.buttons["return"].tap() }
  }
}
