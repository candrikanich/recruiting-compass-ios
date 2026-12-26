import XCTest

/// Drives slow, camera-friendly flows for marketing screen recordings against the LOCAL Supabase
/// stack seeded by `scripts/seed-demo-screenshots.ts` + `scripts/seed-demo-marketing.ts`.
/// Skipped unless `RECORD_MARKETING_CLIPS=1` (pass `TEST_RUNNER_RECORD_MARKETING_CLIPS=1` to xcodebuild).
///
/// The simulator cannot record itself, so each clip is bracketed by `<name>.start` / `<name>.stop`
/// marker files in `MARKETING_CLIP_MARKER_DIR`; `scripts/record-marketing-clips.sh` watches that
/// directory on the host and runs `simctl io recordVideo` between the markers.
final class MarketingClipRecorderTests: XCTestCase {
  private var app: XCUIApplication!
  private var markerDir: URL!

  override func setUpWithError() throws {
    continueAfterFailure = false
    let env = ProcessInfo.processInfo.environment
    try XCTSkipUnless(env["RECORD_MARKETING_CLIPS"] == "1", "Set RECORD_MARKETING_CLIPS=1 to record marketing clips")
    let dir = try XCTUnwrap(env["MARKETING_CLIP_MARKER_DIR"], "MARKETING_CLIP_MARKER_DIR is required")
    markerDir = URL(fileURLWithPath: dir)

    app = XCUIApplication()
    E2ETestEnvironment.configure(app, animated: true)
    app.launchArguments.append("--local-captcha-bypass")
    app.launchEnvironment["API_BASE_URL"] = env["MARKETING_API_BASE_URL"] ?? "http://localhost:3003"
    app.launch()
  }

  @MainActor
  func testRecordClips() throws {
    signIn()
    dismissNoise()
    prewarm()

    let only = ProcessInfo.processInfo.environment["MARKETING_CLIPS"]
      .flatMap { $0.isEmpty ? nil : Set($0.split(separator: ",").map(String.init)) }
    // (name, off-camera setup, recorded flow)
    let clips: [(String, () -> Void, () -> Void)] = [
      ("clip-v1-tour", {}, recordTour),
      ("clip-coaches", {}, recordCoaches),
      ("clip-v3-calendar", scrollDashboardNearCalendar, recordCalendar),
      // Feature clips: one action each, for social posts. They create data, so reseed before re-recording.
      ("clip-add-school", {}, recordAddSchool),
      ("clip-add-coach", {}, recordAddCoach),
      ("clip-email-coach", {}, recordEmailCoach),
      ("clip-add-event", {}, recordAddEvent),
      ("clip-public-profile", {}, recordPublicProfile),
      // Last: confirming a draft consumes it, so reseed before re-recording this one.
      ("clip-v2-forwarded-email", {}, recordForwardedEmail),
    ]
    for (name, setup, flow) in clips where only?.contains(name) ?? true {
      resetToDashboard()
      setup()
      record(name, flow)
    }
  }

  // MARK: - Clips

  /// V1: Dashboard → Schools (scroll) → Vanderbilt detail → its coaches.
  private func recordTour() {
    pause(1.5)
    tapTab("Schools")
    pause(1)
    openRow(containing: "Vanderbilt") // scrolls the list on the way down
    pause(2)
    scrollUntilVisible(app.staticTexts["Coaches"], maxSwipes: 8)
    pause(2.5)
  }

  /// Coaches list → Coach Hale → interaction log.
  private func recordCoaches() {
    tapTab("Coaches")
    pause(1.5)
    openRow(containing: "Hale")
    pause(2)
    swipe(.up, times: 2)
    pause(2.5)
  }

  /// The calendar widget sits ~3 screens down the dashboard; get close off camera so the clip is short.
  private func scrollDashboardNearCalendar() {
    let title = app.staticTexts["Recruiting calendar"]
    for _ in 0..<15 where !(title.exists && title.frame.minY < app.frame.height * 1.4) {
      swipe(.up, times: 1)
    }
    pause(1)
  }

  /// V3: Dashboard recruiting calendar widget → Calendar.
  private func recordCalendar() {
    pause(1)
    scrollUntilVisible(app.staticTexts["Recruiting calendar"], maxSwipes: 4)
    pause(1)
    swipe(.up, times: 1)
    pause(3)
    openMoreRow("Calendar")
    pause(3)
    swipe(.up, times: 1)
    pause(2.5)
  }

  /// V2: Forwarded emails → review a forwarded email → save as interaction → coach detail shows it.
  private func recordForwardedEmail() {
    openMoreRow("Forwarded emails")
    pause(3)
    let confirm = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Review and log")).firstMatch
    XCTAssertTrue(confirm.waitForExistence(timeout: 10), "No pending forwarded-email draft (reseed?)")
    confirm.tap()
    XCTAssertTrue(app.navigationBars["Review forwarded email"].waitForExistence(timeout: 10), "Review sheet did not open")
    pause(2.5)
    // The draft pre-fills the Log Interaction form; its submit button sits at the bottom.
    let save = app.buttons["Log interaction"]
    for _ in 0..<8 where !(save.exists && save.isHittable) {
      swipe(.up, times: 1)
    }
    if !save.exists { dumpScreen("save") }
    XCTAssertTrue(save.exists, "Log Interaction button not found")
    pause(1)
    save.tap()
    XCTAssertTrue(app.navigationBars["Review forwarded email"].waitForNonExistence(timeout: 15), "Draft was not saved")
    pause(2.5)
    tapTab("Coaches")
    pause(1)
    let search = app.descendants(matching: .any)
      .matching(NSPredicate(format: "placeholderValue BEGINSWITH %@ OR label BEGINSWITH %@",
                            "Search coaches", "Search coaches"))
      .firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 5), "Coach search field not found")
    search.tap()
    search.typeText("Whitaker")
    pause(1)
    openRow(containing: "Whitaker") // the first seeded draft is Coach Whitaker's
    pause(2)
    swipe(.up, times: 1)
    pause(2.5)
  }

  // MARK: - Feature clips

  /// Schools → + → search the college database → pick a result (auto-fills the form) → save.
  private func recordAddSchool() {
    tapTab("Schools")
    pause(1)
    tapRequired(app.navigationBars.buttons["Add new school"], "Add new school")
    XCTAssertTrue(app.navigationBars["Add school"].waitForExistence(timeout: 10), "Add School did not open")
    pause(1)
    let search = app.textFields["College search"]
    tapRequired(search, "College search")
    typeSlowly("Duke", into: search)
    let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Duke University'")).firstMatch
    tapRequired(result, "Duke result", timeout: 15)
    pause(2.5) // let the scorecard auto-fill land on camera
    swipe(.up, times: 2)
    pause(1)
    tapRequired(app.buttons["Add school"], "Add School submit")
    expectClosed("Add school", "School was not saved")
    pause(2.5)
  }

  /// Coaches → + → school → role → name + email → save → the new coach's detail.
  private func recordAddCoach() {
    tapTab("Coaches")
    pause(1)
    tapRequired(app.navigationBars.buttons["Add new coach"], "Add new coach")
    XCTAssertTrue(app.navigationBars["Add coach"].waitForExistence(timeout: 10), "Add Coach did not open")
    pause(1)
    choose("Vanderbilt", in: "School")
    pause(0.8)
    choose("Head coach", in: "Role")
    fill("e.g., John", with: "Morgan")
    fill("e.g., Smith", with: "Ellis")
    fill("john.smith@university.edu", with: "mellis@example.edu")
    dismissKeyboard()
    pause(1)
    let save = app.buttons["Add coach"]
    for _ in 0..<6 where !(save.exists && save.isHittable) {
      swipe(.up, times: 1)
    }
    tapRequired(save, "Add Coach submit")
    expectClosed("Add coach", "Coach was not saved")
    pause(2.5)
  }

  /// Coach detail → email → template → fill in → preview of what the coach receives.
  private func recordEmailCoach() {
    tapTab("Coaches")
    pause(1)
    openRow(containing: "Hale")
    pause(1.5)
    let emailRow = app.buttons.matching(NSPredicate(format: "label CONTAINS '@'")).firstMatch
    tapRequired(emailRow, "coach email row")
    tapRequired(app.buttons["quickCommChannelEmail"], "Email channel", timeout: 10)
    pause(1.5)
    let template = app.buttons.matching(NSPredicate(format: "label == %@", "First contact")).firstMatch
    tapRequired(template, "First contact template")
    pause(1.2)
    tapRequired(app.buttons["quickCommTemplateNext"], "Next")
    pause(2)
    swipe(.up, times: 1)
    pause(1)
    tapRequired(app.buttons["quickCommPreviewLink"], "Preview & send")
    // Missing profile fields interrupt with "Complete your info" before the preview; skip past it.
    let complete = app.buttons["quickCommCompleteInfoContinue"]
    if complete.waitForExistence(timeout: 3) { pause(1); complete.tap() }
    XCTAssertTrue(app.navigationBars["Preview"].waitForExistence(timeout: 10), "Email preview did not open")
    pause(2)
    swipe(.up, times: 1)
    pause(2.5)
  }

  /// More → Calendar → + → Add event → type → name → save → the events calendar.
  private func recordAddEvent() {
    openMoreRow("Calendar")
    pause(1)
    tapRequired(app.navigationBars.buttons["Add to calendar"], "Add to calendar")
    tapRequired(app.buttons["Add event"].firstMatch, "Add event")
    XCTAssertTrue(app.navigationBars["Add new event"].waitForExistence(timeout: 10), "Add New Event did not open")
    pause(1)
    choose("Unofficial visit", in: "event-type-picker")
    pause(0.6)
    let name = app.textFields["event-name-field"]
    tapRequired(name, "event name")
    typeSlowly("Junior Day visit", into: name)
    dismissKeyboard()
    pause(1)
    let save = app.buttons["create-event-button"]
    for _ in 0..<8 where !(save.exists && save.isHittable) {
      swipe(.up, times: 1)
    }
    tapRequired(save, "Create event")
    expectClosed("Add new event", "Event was not saved")
    pause(2.5)
  }

  /// More → Public profile → add a value and an award (autosaved) → the coach-facing preview.
  private func recordPublicProfile() {
    openMoreRow("Public profile")
    pause(2)
    let valueField = app.textFields["Add a value (e.g. Academics, Faith)"]
    // One swipe moves most of a screen here, so stop as soon as the field is usable or it overshoots into the preview.
    let usable = { valueField.exists && valueField.isHittable && valueField.frame.midY < self.app.frame.height * 0.8 }
    for _ in 0..<8 where !usable() {
      swipe(.up, times: 1)
    }
    pause(0.8)
    tapRequired(valueField, "values field")
    typeSlowly("Leadership", into: valueField)
    tapNear(valueField, buttonLabel: "Add")
    pause(1.2)
    // Year first: its number pad has no return key, so finish on the title field's keyboard, which does.
    let award = app.textFields["Award title"]
    let year = app.textFields["Year"]
    scrollUntilVisible(year, maxSwipes: 3)
    tapRequired(year, "award year")
    typeSlowly("2026", into: year)
    tapRequired(award, "award title")
    typeSlowly("All-Conference First Team", into: award)
    tapNear(award, buttonLabel: "Add")
    dismissKeyboard()
    pause(1.5)
    scrollUntilVisible(app.staticTexts["What coaches see"], maxSwipes: 12)
    pause(1)
    swipe(.up, times: 1)
    pause(2.5)
  }

  // MARK: - Form helpers

  private func tapRequired(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 5) {
    if !element.waitForExistence(timeout: timeout) { dumpScreen("missing-\(what)") }
    XCTAssertTrue(element.exists, "\(what) not found")
    element.tap()
  }

  /// A form that stays open after its submit tap usually shows why (validation, duplicate alert): keep the screen.
  private func expectClosed(_ navigationTitle: String, _ message: String) {
    let closed = app.navigationBars[navigationTitle].waitForNonExistence(timeout: 15)
    if !closed { dumpScreen("still-open-\(navigationTitle)") }
    XCTAssertTrue(closed, message)
  }

  /// One key at a time so the viewer can read along; `typeText` with a whole string is a blur on video.
  private func typeSlowly(_ text: String, into element: XCUIElement) {
    for character in text {
      element.typeText(String(character))
      pause(0.06)
    }
    pause(0.6)
  }

  /// Form inputs carry no accessibility label, so match the placeholder.
  private func fill(_ placeholder: String, with text: String) {
    let field = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", placeholder)).firstMatch
    scrollUntilVisible(field, maxSwipes: 4)
    tapRequired(field, placeholder)
    typeSlowly(text, into: field)
  }

  /// SwiftUI menu pickers render as one button whose label joins value, title and "required" with commas
  /// ("Select School, School, required"). Match a whole comma-separated part, or the "Schools" tab matches too.
  private func choose(_ option: String, in picker: String) {
    let byLabel = NSPredicate(format: "label BEGINSWITH %@ OR label CONTAINS %@ OR label ENDSWITH %@",
                              "\(picker),", ", \(picker),", ", \(picker)")
    // A labeled row wraps an inner "Select <field>" button whose wrapper frame can span later sections (Tags),
    // so tapping the wrapper lands on the wrong control. Prefer the inner button.
    let inner = app.buttons["Select \(picker)"]
    let button = app.buttons.matching(byLabel).firstMatch
    let control = inner.waitForExistence(timeout: 2)
      ? inner
      : button.exists ? button : app.descendants(matching: .any).matching(identifier: picker).firstMatch
    scrollUntilVisible(control, maxSwipes: 4)
    tapRequired(control, "picker \(picker)")
    pause(0.8)
    let item = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", option)).firstMatch
    if item.waitForExistence(timeout: 3) {
      item.tap()
    } else if app.pickerWheels.firstMatch.exists {
      app.pickerWheels.firstMatch.adjust(toPickerWheelValue: option)
      app.toolbars.buttons["Done"].tap()
    } else {
      dumpScreen("picker-\(picker)")
      XCTFail("Option \(option) not found in \(picker)")
    }
  }

  /// The values and awards rows each pair a text field with an "Add" button; take the one on the field's row.
  private func tapNear(_ field: XCUIElement, buttonLabel: String) {
    let buttons = app.buttons.matching(identifier: buttonLabel).allElementsBoundByIndex
    let sameRow = buttons.min { abs($0.frame.midY - field.frame.midY) < abs($1.frame.midY - field.frame.midY) }
    guard let sameRow else {
      dumpScreen("add-\(buttonLabel)")
      return XCTFail("No \(buttonLabel) button near field")
    }
    sameRow.tap()
  }

  private func dismissKeyboard() {
    guard app.keyboards.firstMatch.exists else { return }
    let done = app.toolbars.buttons["Done"]
    if done.exists {
      done.tap()
    } else {
      // Number pads have no return key: end on a text field instead.
      tapRequired(app.keyboards.buttons["return"], "keyboard return key")
    }
    pause(0.5)
  }

  // MARK: - Recording markers

  private func record(_ name: String, _ flow: () -> Void) {
    touchMarker("\(name).start")
    pause(2) // recordVideo needs a moment before the first frame lands.
    flow()
    touchMarker("\(name).stop")
    pause(2)
  }

  private func touchMarker(_ fileName: String) {
    let url = markerDir.appendingPathComponent(fileName)
    XCTAssertNoThrow(try Data().write(to: url), "Cannot write marker \(url.path)")
  }

  /// Writes the screen + hierarchy next to the markers so a failed lookup is diagnosable without an xcresult.
  private func dumpScreen(_ name: String) {
    try? app.screenshot().pngRepresentation.write(to: markerDir.appendingPathComponent("debug-\(name).png"))
    try? Data(app.debugDescription.utf8).write(to: markerDir.appendingPathComponent("debug-\(name).txt"))
  }

  // MARK: - Navigation helpers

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
    XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30),
                  "Never reached the dashboard — sign-in failed")
    sleep(5)
  }

  /// Clears the system password prompt plus dismissible dashboard chrome.
  private func dismissNoise() {
    let notNow = app.buttons["Not now"]
    if notNow.waitForExistence(timeout: 5) { notNow.tap() }
    let dismiss = app.buttons["Dismiss"]
    if dismiss.waitForExistence(timeout: 5) { dismiss.tap() }
    sleep(1)
  }

  /// Loads the school-detail map tiles off camera so the tour clip never shows a blank grid.
  private func prewarm() {
    tapTab("Schools")
    openRow(containing: "Vanderbilt")
    sleep(15)
    popToRoot()
  }

  private func resetToDashboard() {
    popToRoot()
    tapTab("Home")
    app.tabBars.buttons["Home"].tap() // re-tapping the selected tab scrolls it to the top
    sleep(2)
  }

  /// Quick Communication opens as a sheet with its own navigation stack, so two back buttons exist at once.
  /// Pop the sheet's stack (it comes first in the tree), then close it with Done.
  private func dismissSheet() {
    let backs = app.navigationBars.buttons.matching(identifier: "BackButton")
    guard backs.count > 1 else { return }
    for _ in 0..<4 where backs.count > 1 {
      backs.firstMatch.tap()
      sleep(1)
    }
    let done = app.buttons["Done"].firstMatch
    if done.exists { done.tap() } else { app.swipeDown(velocity: .fast) }
    sleep(1)
  }

  private func popToRoot() {
    dismissSheet()
    // Some pushed screens hide the tab bar, others keep it collapsed; both have the system back button.
    // Add forms use a custom "Back to …" button, and saving pushes the new item's detail on top of the form.
    let customBack = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Back to"))
    for _ in 0..<4 {
      let back = app.navigationBars.buttons["BackButton"]
      if back.exists {
        back.tap()
      } else if customBack.firstMatch.exists {
        customBack.firstMatch.tap()
      } else if !app.tabBars.firstMatch.exists {
        app.navigationBars.buttons.firstMatch.tap()
      } else {
        break
      }
      sleep(1)
    }
  }

  /// Scrolling collapses the tab bar to just the selected tab; scrolling back up restores the others.
  private func restoreTabBar() {
    // Collapsed, the bar shows only the selected tab's button.
    var isExpanded: Bool { app.tabBars.buttons.count > 1 }
    guard !isExpanded else { return }
    // Tapping the collapsed tab expands the bar (and scrolls its root back to the top).
    app.tabBars.buttons.firstMatch.tap()
    pause(1.2)
    for _ in 0..<8 where !isExpanded {
      swipe(.down, times: 1)
    }
    if !isExpanded { dumpScreen("tabbar-collapsed") }
  }

  private func tapTab(_ title: String) {
    popToRoot()
    restoreTabBar()
    let tab = MainTabNavigator.Tab(rawValue: title)!
    let reached = MainTabNavigator(app: app).goTo(tab)
    if !reached { dumpScreen("tab-\(title)") }
    XCTAssertTrue(reached, "Tab \(title) not reached")
    sleep(1)
  }

  private func openMoreRow(_ rowTitle: String) {
    popToRoot()
    restoreTabBar()
    let onMore = MainTabNavigator(app: app).goToMore()
    if !onMore { dumpScreen("more-\(rowTitle)") }
    XCTAssertTrue(onMore, "More tab not reached")
    pause(1)
    let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", rowTitle)).firstMatch
    // The More list is lazy: rows in the lower sections don't exist until scrolled to.
    if !row.waitForExistence(timeout: 3) { scrollUntilVisible(row, maxSwipes: 6) }
    XCTAssertTrue(row.exists, "More row \(rowTitle) not found")
    if !row.isHittable { swipe(.up, times: 1) }
    row.tap()
    XCTAssertTrue(app.navigationBars["More"].waitForNonExistence(timeout: 10),
                  "Still on More after tapping \(rowTitle)")
  }

  private func openRow(containing text: String) {
    // Lists are lazy: rows below the fold don't exist until scrolled to, and the tab bar overlaps the bottom.
    let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    _ = row.waitForExistence(timeout: 5)
    for _ in 0..<10 where !(row.exists && row.isHittable && row.frame.maxY < app.frame.height * 0.85) {
      swipe(.up, times: 1)
    }
    if !row.exists { dumpScreen("missing-\(text)") }
    XCTAssertTrue(row.exists, "Row containing \(text) not found")
    pause(0.8)
    row.tap()
    sleep(2)
  }

  private enum Direction { case up, down }

  /// Slow drags from the lower third, clear of maps and horizontal carousels.
  private func swipe(_ direction: Direction, times: Int) {
    let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
    let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
    for _ in 0..<times {
      let (from, to) = direction == .up ? (low, high) : (high, low)
      from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 600, thenHoldForDuration: 0.3)
      pause(0.8)
    }
  }

  private func scrollUntilVisible(_ element: XCUIElement, maxSwipes: Int) {
    let settled = { element.exists && element.isHittable && element.frame.midY < self.app.frame.height * 0.6 }
    for _ in 0..<maxSwipes where !settled() {
      swipe(.up, times: 1)
    }
  }

  private func pause(_ seconds: Double) {
    Thread.sleep(forTimeInterval: seconds)
  }
}
