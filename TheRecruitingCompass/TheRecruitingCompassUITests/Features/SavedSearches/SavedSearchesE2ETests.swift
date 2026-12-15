import XCTest

/// Saved and recent searches on the Schools list, against the local E2E stack (never prod).
final class SavedSearchesE2ETests: XCTestCase {
  private var app: XCUIApplication!

  /// The canonical seeded parent (`scripts/seed-e2e.ts`) with its two schools.
  private let email = "test@example.com"
  private let password = "TestPassword1"

  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
  }

  // MARK: - Helpers

  private func signInAndOpenSchools() {
    app.loginAsParent(email: email, password: password)
    XCTAssertTrue(app.waitForLogin(timeout: 20), "The seeded parent should sign in")
    XCTAssertTrue(MainTabNavigator(app: app).goTo(.schools), "Should open the Schools tab")
    XCTAssertTrue(app.staticTexts["Duke University"].waitForExistence(timeout: 15), "Seeded schools should load")
  }

  private var searchField: XCUIElement { app.searchFields.firstMatch }

  private func typeSearch(_ text: String, submit: Bool = false) {
    searchField.tap()
    searchField.typeText(text)
    if submit { app.keyboards.buttons["Search"].tap() }
  }

  private func clearSearch() {
    let clear = searchField.buttons["Clear text"]
    if clear.waitForExistence(timeout: 2) { clear.tap() }
  }

  // MARK: - Tests

  @MainActor
  func testSaveASearchThenApplyItRestoresTheTextAndTheFilteredList() throws {
    signInAndOpenSchools()
    let savedName = "Duke only \(Int(Date().timeIntervalSince1970))"

    typeSearch("Duke")
    XCTAssertFalse(app.staticTexts["Wake Forest University"].exists, "Search should filter the list")
    app.buttons["savedSearchesMenu"].tap()
    app.buttons["Save this search"].tap()
    let name = app.textFields["saveSearchName"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText(savedName)
    app.buttons["saveSearchConfirm"].tap()
    XCTAssertTrue(name.waitForNonExistence(timeout: 10), "The save sheet should close after saving")

    clearSearch()
    XCTAssertTrue(app.staticTexts["Wake Forest University"].waitForExistence(timeout: 5), "Clearing shows every school again")

    app.buttons["savedSearchesMenu"].tap()
    XCTAssertTrue(app.buttons[savedName].waitForExistence(timeout: 5), "The saved search is in the menu")
    app.buttons[savedName].tap()

    XCTAssertEqual(searchField.value as? String, "Duke", "Applying restores the search text")
    XCTAssertTrue(app.staticTexts["Duke University"].exists)
    XCTAssertTrue(app.staticTexts["Wake Forest University"].waitForNonExistence(timeout: 5), "Applying restores the filtering")
  }

  @MainActor
  func testRecentSearchesDoNotSurviveSignOutAndSignIn() throws {
    signInAndOpenSchools()

    typeSearch("Duke", submit: true)
    clearSearch()
    searchField.tap()
    XCTAssertTrue(app.buttons["Duke"].waitForExistence(timeout: 5), "A submitted search shows as a recent one")

    // Sign out from the Dashboard, then sign back in as the same user.
    app.buttons["Cancel"].tap()
    XCTAssertTrue(MainTabNavigator(app: app).goTo(.dashboard))
    let logOut = app.buttons["Log out"]
    for _ in 0..<6 where !logOut.isHittable { app.swipeUp() }
    logOut.tap()
    XCTAssertTrue(app.buttons["Sign in to your account"].waitForExistence(timeout: 15), "Should reach the landing screen")

    app.loginAsParent(email: email, password: password)
    XCTAssertTrue(app.waitForLogin(timeout: 20), "Should sign in again")
    XCTAssertTrue(MainTabNavigator(app: app).goTo(.schools))
    XCTAssertTrue(app.staticTexts["Duke University"].waitForExistence(timeout: 15))

    searchField.tap()
    XCTAssertTrue(app.staticTexts["Recent searches"].waitForNonExistence(timeout: 3), "No recent searches after sign-in")
    XCTAssertFalse(app.buttons["Duke"].exists, "The last user's recent search must be gone")
  }
}
