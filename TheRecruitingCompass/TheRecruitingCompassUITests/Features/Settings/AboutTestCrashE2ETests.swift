import XCTest

/// The test crash is a TestFlight-only affordance: seven taps on the version row reveal it, a confirmation
/// explains what happens, and App Store (and Debug) builds never offer it. The tests never confirm the crash.
final class AboutTestCrashE2ETests: XCTestCase {
  private var app: XCUIApplication!

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  private func openAbout(asTestFlight: Bool) throws {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    if asTestFlight { app.launchArguments.append("--uitesting-testflight") }
    app.launch()
    let navigator = MainTabNavigator(app: app)
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    guard app.waitForLogin(timeout: 10) else {
      throw XCTSkip("Login failed - Supabase may not be configured")
    }
    guard navigator.goToSettings() else {
      throw XCTSkip("Settings screen not reachable - navigation may not be wired")
    }
    let aboutRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "About & feedback")).firstMatch
    var attempts = 0
    while !aboutRow.isHittable && attempts < 6 {
      app.swipeUp()
      attempts += 1
    }
    aboutRow.tap()
    XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 10), "About screen should open")
  }

  @MainActor
  private func tapVersionRow(times: Int) {
    let version = app.descendants(matching: .any)["aboutAppVersion"]
    var attempts = 0
    while !version.isHittable && attempts < 6 {
      app.swipeUp()
      attempts += 1
    }
    for _ in 0..<times { version.tap() }
  }

  @MainActor
  func testAbout_testFlight_sevenVersionTapsOfferTestCrashWithConfirmation() throws {
    try openAbout(asTestFlight: true)
    tapVersionRow(times: 7)

    let crash = app.buttons["Send test crash"]
    XCTAssertTrue(crash.waitForExistence(timeout: 5), "TestFlight builds should offer the test crash")
    crash.tap()
    XCTAssertEqual(app.state, .runningForeground, "Tapping the row must ask first, not crash")
    XCTAssertTrue(app.staticTexts["Send a test crash?"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Close The Recruiting Compass"].exists)
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.buttons["Send test crash"].exists, "Cancelling must leave the app running")
  }

  @MainActor
  func testAbout_notTestFlight_neverOffersTestCrash() throws {
    try openAbout(asTestFlight: false)
    tapVersionRow(times: 10)
    XCTAssertFalse(app.buttons["Send test crash"].waitForExistence(timeout: 2))
  }
}
