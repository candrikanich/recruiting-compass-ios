import XCTest

/// The Help center FAQ lists the parent-before-athlete and analytics opt-out entries (ios#815), and they
/// expand like every other FAQ row.
final class HelpFaqE2ETests: XCTestCase {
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
  private func openFaq() throws {
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    guard app.waitForLogin(timeout: 10) else {
      throw XCTSkip("Login failed - Supabase may not be configured")
    }
    guard navigator.goToMoreSection("Help center") else {
      throw XCTSkip("Help center not reachable - navigation may not be wired")
    }
    let faqRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "FAQ")).firstMatch
    XCTAssertTrue(faqRow.waitForExistence(timeout: 5), "FAQ row should exist")
    faqRow.tap()
    XCTAssertTrue(app.navigationBars["FAQ"].waitForExistence(timeout: 10), "FAQ screen should open")
  }

  @MainActor
  private func expandEntry(question: String) -> XCUIElement {
    let row = app.buttons[question]
    var attempts = 0
    while !row.isHittable && attempts < 10 {
      app.swipeUp()
      attempts += 1
    }
    XCTAssertTrue(row.exists, "FAQ should list '\(question)'")
    row.tap()
    return row
  }

  @MainActor
  func testFaq_parentBeforeAthleteEntryExpandsToItsAnswer() throws {
    try openFaq()
    _ = expandEntry(question: "I signed up before my athlete. What do I see?")
    let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "The steps are read-only for you")).firstMatch
    XCTAssertTrue(answer.waitForExistence(timeout: 5), "Answer should show after expanding")
    add(app.takeScreenshot(name: "faq-parent-before-athlete"))
  }

  @MainActor
  func testFaq_analyticsOptOutEntryPointsToPrivacySettings() throws {
    try openFaq()
    _ = expandEntry(question: "Can I turn off analytics?")
    let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Settings → Privacy")).firstMatch
    XCTAssertTrue(answer.waitForExistence(timeout: 5), "Answer should name the Privacy settings location")
    add(app.takeScreenshot(name: "faq-analytics-opt-out"))
  }
}
