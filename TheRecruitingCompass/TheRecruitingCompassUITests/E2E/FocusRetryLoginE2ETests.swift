import XCTest

/// Drives `tapUntilFocused` on the real login screen. Never signs in; run it only against the local
/// E2E stack (`scripts/e2e/nightly-local.sh --only-testing TheRecruitingCompassUITests/FocusRetryLoginE2ETests`).
final class FocusRetryLoginE2ETests: XCTestCase {
  private var app: XCUIApplication!

  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
    let signIn = app.buttons["Sign in to your account"]
    XCTAssertTrue(signIn.waitForExistence(timeout: 10), "Landing screen should be visible")
    signIn.tap()
  }

  func testTapUntilFocusedFocusesTheEmailField() {
    let email = app.textFields.firstMatch
    XCTAssertTrue(email.waitForExistence(timeout: 5))
    XCTAssertTrue(email.tapUntilFocused())
  }

  func testTapUntilFocusedReportsFailureForAnElementThatCannotTakeFocus() {
    let submit = app.buttons["Sign in to account"]
    XCTAssertTrue(submit.waitForExistence(timeout: 5))
    XCTAssertFalse(submit.tapUntilFocused(attempts: 1, timeout: 1))
  }
}
