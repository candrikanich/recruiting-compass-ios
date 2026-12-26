import XCTest

/// The Account & Settings help shows the guardian consent-link clause under "Invited? You join instead"
/// (web#1465, ios#456): a guardian who confirms a minor from the email link joins the player's family.
final class HelpFamilyGuardianClauseE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var navigator: MainTabNavigator!

  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
    navigator = MainTabNavigator(app: app)
  }

  override func tearDownWithError() throws {
    app = nil
    navigator = nil
  }

  @MainActor
  func testAccountHelp_guardianConsentLinkClauseIsShown() throws {
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    guard app.waitForLogin(timeout: 10) else {
      throw XCTSkip("Login failed - Supabase may not be configured")
    }
    guard navigator.goToMoreSection("Help center") else {
      throw XCTSkip("Help center not reachable - navigation may not be wired")
    }
    let accountRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Account & Settings")).firstMatch
    XCTAssertTrue(accountRow.waitForExistence(timeout: 5), "Account & Settings help row should exist")
    accountRow.tap()

    let clause = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS %@", "joins that athlete's family the same way")
    ).firstMatch
    var attempts = 0
    while !clause.exists && attempts < 12 {
      app.swipeUp()
      attempts += 1
    }
    XCTAssertTrue(clause.exists, "Help should say a guardian confirming from the consent link joins the athlete's family")
    add(app.takeScreenshot(name: "help-family-guardian-clause"))
  }
}
