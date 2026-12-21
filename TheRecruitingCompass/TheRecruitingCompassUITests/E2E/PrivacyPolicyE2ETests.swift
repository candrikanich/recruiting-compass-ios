import XCTest

final class PrivacyPolicyE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: SignupScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()

    screen = SignupScreenObject(app: app)
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
  }

  /// web#2268: the Privacy screen shows the December 20 revision and says every non-transactional email has an
  /// unsubscribe link, never that follow-up reminders and event alerts lack one.
  @MainActor
  func testPrivacyScreenShowsDecember20RevisionAndUnsubscribeSentence() throws {
    screen.navigateToSignup()
    screen.selectRole(.parent)
    XCTAssertTrue(screen.firstNameField.waitForExistence(timeout: 5), "Signup form should be visible")
    app.scrollViews.firstMatch.swipeUp()
    screen.privacyPolicyLink.waitAndTap()

    let lastUpdated = app.staticTexts.matching(
      NSPredicate(format: "label == %@", "Last updated: December 20, 2026")
    ).firstMatch
    XCTAssertTrue(lastUpdated.waitForExistence(timeout: 5), "Privacy should show Last updated: December 20, 2026")

    let sentence = "Each non-transactional email has an unsubscribe link."
    let intro = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", sentence)).firstMatch
    XCTAssertTrue(intro.waitForExistence(timeout: 5), "Privacy should say each non-transactional email has an unsubscribe link")
    let stale = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "no unsubscribe link"))
    XCTAssertEqual(stale.count, 0, "Privacy should not say any email lacks an unsubscribe link")
  }
}
