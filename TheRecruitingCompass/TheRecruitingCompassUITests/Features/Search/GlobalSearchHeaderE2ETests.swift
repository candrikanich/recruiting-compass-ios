import XCTest

/// On iPhone, global search opens from the Dashboard header; the tab bar keeps Interactions and has no Search tab.
final class GlobalSearchHeaderE2ETests: XCTestCase {
  private var app: XCUIApplication!

  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
  }

  override func tearDownWithError() throws {
    app = nil
  }

  @MainActor
  func testDashboardSearchButton_opensSearchSheet_andTabBarKeepsInteractions() throws {
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    guard app.waitForLogin(timeout: 10) else {
      throw XCTSkip("Login failed - Supabase may not be configured")
    }

    XCTAssertTrue(app.tabBars.buttons["Interactions"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.tabBars.buttons["Search"].exists)

    let searchButton = app.buttons["dashboard.search"]
    XCTAssertTrue(searchButton.waitForExistence(timeout: 5))
    searchButton.tap()

    XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["search.scope.All"].exists)

    app.navigationBars["Search"].buttons["Done"].tap()
    XCTAssertTrue(searchButton.waitForExistence(timeout: 5))
  }
}
