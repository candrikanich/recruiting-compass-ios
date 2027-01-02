import XCTest

/// Captures App Store screenshots against the LOCAL Supabase stack seeded by
/// `scripts/seed-demo-screenshots.ts`. Not part of the regular E2E run: it is
/// skipped unless `CAPTURE_SCREENSHOTS=1` is set in the test environment.
final class AppStoreScreenshotTests: XCTestCase {
  private var app: XCUIApplication!

  override func setUpWithError() throws {
    continueAfterFailure = false
    try XCTSkipUnless(
      ProcessInfo.processInfo.environment["CAPTURE_SCREENSHOTS"] == "1",
      "Set CAPTURE_SCREENSHOTS=1 to capture App Store screenshots"
    )
    app = XCUIApplication()
    E2ETestEnvironment.configure(app, animated: true)
    app.launchArguments.append("--local-captcha-bypass")
    // Timeline and Action Items are served by the web API; run it locally (`nuxi dev` on :3003).
    app.launchEnvironment["API_BASE_URL"] =
      ProcessInfo.processInfo.environment["SCREENSHOT_API_BASE_URL"] ?? "http://localhost:3003"
    app.launch()
  }

  @MainActor
  func testCaptureScreens() throws {
    // continueAfterFailure stays false: a failed sign-in or navigation must stop the run rather than
    // save the previous screen under the next destination's name.
    signIn()
    dismissNoise()
    XCTAssertFalse(
      app.staticTexts["Recommended schools"].exists,
      "Home recommends real colleges: run scripts/seed-demo-screenshots.ts"
    )
    XCTAssertTrue(app.staticTexts["Welcome back, Jordan!"].isHittable, "Home is not scrolled to the top")
    capture("01-dashboard")

    openSection("Schools")
    XCTAssertTrue(
      app.staticTexts["Bramblewood State University"].waitForExistence(timeout: 30),
      "Schools list does not show the seeded colleges: run scripts/seed-demo-screenshots.ts"
    )
    capture("02-schools")
    openRow(containing: "Larkspur Ridge")
    sleep(15) // Apple Maps tiles load over the network; an unloaded map is a blank grid.
    capture("03-school-detail")

    openSection("Coaches")
    capture("04-coaches")
    openSection("Interactions")
    capture("05-interactions")
    openSection("Timeline")
    let juniorYear = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "Junior year"))
    XCTAssertTrue(juniorYear.firstMatch.waitForExistence(timeout: 60), "Timeline did not load: is the web API up?")
    capture("06-timeline")
    openSection("Performance")
    capture("07-performance")
    openSection("Calendar")
    capture("08-events")
    openFamilyManagement()
    let parent = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Dana Rivera"))
    XCTAssertTrue(parent.firstMatch.waitForExistence(timeout: 30), "Family screen does not show the seeded parent")
    capture("09-family")
  }

  // MARK: - Helpers

  private func signIn() {
    let signInLanding = app.buttons["Sign in to your account"]
    XCTAssertTrue(signInLanding.waitForExistence(timeout: 15))
    signInLanding.tap()

    let email = app.textFields.firstMatch
    XCTAssertTrue(email.waitForExistence(timeout: 10))
    XCTAssertTrue(email.tapUntilFocused(), "Email field never took keyboard focus")
    email.typeText("jordan@example.com")

    let password = app.secureTextFields.firstMatch
    XCTAssertTrue(password.tapUntilFocused(), "Password field never took keyboard focus")
    password.typeText("DemoPassword1")

    app.buttons["Sign in to account"].tap()
    // The greeting is on Home in both layouts; iPad may open with the sidebar showing or hidden.
    let landmark = app.staticTexts["Welcome back, Jordan!"]
    XCTAssertTrue(landmark.waitForExistence(timeout: 90), "Never reached the dashboard — sign-in failed")
    sleep(5)
  }

  /// Clears the system password prompt plus dismissible dashboard chrome that would clutter store shots
  /// (the Founding Family banner mentions price, which a store image must not).
  private func dismissNoise() {
    // The password prompt belongs to the system, not the app, on current iOS.
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let notNow = [app, springboard].map {
      $0.buttons.matching(NSPredicate(format: "label ==[c] %@", "not now")).firstMatch
    }
    for _ in 0..<15 where !notNow.contains(where: \.exists) { sleep(2) }
    notNow.first(where: \.exists)?.tap()
    // With the iPad sidebar showing, a tap on the content only closes the sidebar.
    hideSidebar()
    // By full label: "Next up" rows have their own "Dismiss" links.
    let dismiss = app.buttons["Dismiss founding family banner"]
    _ = dismiss.waitForExistence(timeout: 30)
    // A tap during the sidebar's closing animation is lost, so tap until the banner is gone.
    for _ in 0..<3 where dismiss.exists {
      dismiss.tap()
      sleep(4)
    }
    // The one-time "Next up" explainer would take up half of the Home image.
    let gotIt = app.buttons["Got it"]
    if gotIt.waitForExistence(timeout: 10) { gotIt.tap() }
    sleep(3)
    hideSidebar()
    XCTAssertFalse(notNow.contains(where: \.exists), "Password prompt still on the dashboard")
    XCTAssertFalse(app.staticTexts["Founding Family: free for life"].exists, "Price banner still on the dashboard")
  }

  private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

  /// Family management sits under Settings rather than having its own tab or sidebar entry.
  private func openFamilyManagement() {
    openSection("Settings")
    let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Family management")).firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10), "Family management row not found")
    row.tap()
    sleep(3)
  }

  /// iPad: sidebar destination. iPhone: tab-bar tab, or a row in the More menu for the overflow features.
  private func openSection(_ title: String) {
    guard isPad else { openPhoneSection(title); return }
    openSidebarSection(title)
  }

  private func openPhoneSection(_ title: String) {
    // Pushed detail screens hide the tab bar; pop back to a root screen first.
    // Only ever the back button: mid-transition the tab bar is briefly absent, and the first
    // navigation-bar button of a root screen ("Add school") is not a way back.
    for _ in 0..<5 where !app.tabBars.firstMatch.waitForExistence(timeout: 5) {
      let back = app.navigationBars.buttons["BackButton"]
      if back.exists { back.tap() }
    }
    let navigator = MainTabNavigator(app: app)
    let tabs = ["Home", "Schools", "Coaches", "Interactions"]
    if tabs.contains(title) {
      let tab = MainTabNavigator.Tab(rawValue: title)!
      XCTAssertTrue(navigator.goTo(tab), "Tab \(title) not reached")
    } else {
      openMoreRow(title, navigator: navigator)
    }
    sleep(3)
  }

  /// Opens a More-menu row. Destination nav-bar titles differ from row titles ("Performance metrics"),
  /// so success means leaving the More screen, not matching a title.
  private func openMoreRow(_ rowTitle: String, navigator: MainTabNavigator) {
    XCTAssertTrue(navigator.goToMore(), "More tab not reached")
    let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", rowTitle)).firstMatch
    // Lower sections ("Account") are not in the lazy List until scrolled to.
    for _ in 0..<6 where !(row.waitForExistence(timeout: 3) && row.isHittable) {
      app.swipeUp()
    }
    XCTAssertTrue(row.exists, "More row \(rowTitle) not found")
    row.tap()
    XCTAssertTrue(app.navigationBars["More"].waitForNonExistence(timeout: 10), "Still on More after tapping \(rowTitle)")
  }

  /// Reveals the sidebar first when it is collapsed. The dashboard has same-named stat tiles, so the
  /// sidebar entry is the match sitting in the leading column.
  private func openSidebarSection(_ title: String) {
    func sidebarItem() -> XCUIElement? {
      app.staticTexts.matching(NSPredicate(format: "label == %@", title))
        .allElementsBoundByIndex.first { $0.frame.midX < 330 && $0.frame.midY > 100 }
    }
    // With the sidebar hidden, iPad shows the four main destinations in a top bar.
    if ["Home", "Schools", "Coaches", "Interactions"].contains(title), !app.buttons["Hide Sidebar"].exists {
      let topTab = app.buttons.matching(NSPredicate(format: "label == %@", title))
        .allElementsBoundByIndex.first { $0.frame.midY < 90 }
      if let topTab {
        topTab.tap()
        sleep(3)
        return
      }
    }
    // Open it before searching: with it hidden, same-named content could match instead.
    let show = app.buttons.matching(NSPredicate(format: "label IN %@", ["Show Sidebar", "Toggle sidebar"])).firstMatch
    if show.waitForExistence(timeout: 10) { show.tap() }
    // The sidebar slides in, and its rows are not in the tree until it has.
    for _ in 0..<10 where sidebarItem() == nil { sleep(2) }
    guard let item = sidebarItem() else {
      XCTFail("Sidebar item \(title) not found")
      return
    }
    item.tap()
    sleep(3)
  }

  private func openRow(containing text: String) {
    let predicate = NSPredicate(format: "label CONTAINS %@", text)
    let row = app.descendants(matching: .any).matching(predicate).firstMatch
    // Lists are lazy: a row below the fold is not in the tree until scrolled near.
    for _ in 0..<4 where !row.waitForExistence(timeout: 5) {
      app.swipeUp()
    }
    guard row.exists else {
      XCTFail("Row containing \(text) not found")
      return
    }
    row.tap()
    sleep(3)
  }

  /// iPad can leave the sidebar over the screen.
  private func hideSidebar() {
    let hide = app.buttons["Hide Sidebar"]
    if hide.exists { hide.tap(); sleep(2) }
  }

  /// A store image must never show a spinner, so wait out any that is still on screen.
  private func capture(_ name: String) {
    sleep(2)
    hideSidebar()
    for failure in ["Couldn't load", "Failed to load", "Some items couldn't load"] {
      let banner = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", failure)).firstMatch
      XCTAssertFalse(banner.exists, "Error on screen when capturing \(name)")
    }
    XCTAssertTrue(
      app.activityIndicators.firstMatch.waitForNonExistence(timeout: 60),
      "Still loading when capturing \(name)"
    )
    sleep(1)
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
