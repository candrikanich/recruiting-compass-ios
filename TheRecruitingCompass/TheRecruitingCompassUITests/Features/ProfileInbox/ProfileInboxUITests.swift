import XCTest

/// Player details > Inbox (ios#828), driven through the Debug-only `--profile-inbox-gallery`: the real Inbox over an
/// in-memory service, so no backend or sign-in is needed. Seeded leads: l1 interest/pending, l2 contact/pending,
/// l3 contact/resolved, l4 interest/dismissed.
final class ProfileInboxUITests: XCTestCase {
  private var app: XCUIApplication!

  private func launch(_ extraArguments: String...) {
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments.append("--profile-inbox-gallery")
    app.launchArguments.append(contentsOf: extraArguments)
    app.launch()
  }

  private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

  private func summary(_ id: String) -> XCUIElement { element("inbox-summary-\(id)") }

  @MainActor
  func testInboxShowsCountsAndOpenLeadsWithBadgesAndHidesDismissed() {
    launch()

    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))
    XCTAssertTrue(element("inbox-stat-interest").label.contains("Interest this month"))
    XCTAssertTrue(element("inbox-stat-interest").label.contains("2"))
    XCTAssertTrue(element("inbox-stat-contact").label.contains("Contact this month"))
    XCTAssertTrue(element("inbox-stat-contact").label.contains("1"))

    let interest = summary("l1").label
    for text in ["Interest", "Needs coach", "Dana Reyes", "Head coach · Women's soccer · State University", "Today"] {
      XCTAssertTrue(interest.contains(text), "\(text) missing from \"\(interest)\"")
    }
    XCTAssertTrue(
      interest.hasPrefix("Interest, Needs coach, Dana Reyes"), "VoiceOver reads type, status, then coach: \(interest)")
    XCTAssertGreaterThanOrEqual(app.buttons["inbox-assign-l1"].frame.height, 44)
    XCTAssertGreaterThanOrEqual(app.buttons["inbox-dismiss-l1"].frame.height, 44)
    XCTAssertTrue(summary("l2").label.contains("3d ago"))
    XCTAssertTrue(summary("l3").label.contains("Tracked"))
    XCTAssertTrue(app.buttons["inbox-view-interaction-l3"].exists, "a tracked lead offers View interaction")
    XCTAssertFalse(app.buttons["inbox-assign-l3"].exists)
    XCTAssertFalse(summary("l4").exists, "Open hides dismissed leads")

    app.buttons["All"].tap()
    XCTAssertTrue(summary("l4").waitForExistence(timeout: 5), "All shows dismissed leads")
    XCTAssertFalse(app.buttons["inbox-dismiss-l4"].exists, "a dismissed lead offers no actions")
  }

  @MainActor
  func testTheFamilyCanReadTheCoachEmailAndOpenALongMessage() {
    launch()
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))

    XCTAssertTrue(element("inbox-unverified-note").exists)
    XCTAssertEqual(element("inbox-email-l1").label, "dana.reyes@example.edu")
    XCTAssertEqual(element("inbox-email-l2").label, "No email left")
    XCTAssertFalse(app.buttons["inbox-note-toggle-l2"].exists, "a short message needs no toggle")

    let toggle = app.buttons["inbox-note-toggle-l1"]
    XCTAssertGreaterThanOrEqual(toggle.frame.height, 44)
    let closedHeight = element("inbox-note-l1").frame.height
    toggle.tap()
    XCTAssertTrue(toggle.label.hasPrefix("Show less"))
    XCTAssertGreaterThan(element("inbox-note-l1").frame.height, closedHeight)
  }

  @MainActor
  func testDismissRemovesTheLeadFromOpenAndAllStillShowsIt() {
    launch()
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))

    app.buttons["inbox-dismiss-l1"].tap()

    XCTAssertTrue(summary("l1").waitForNonExistence(timeout: 5), "A dismissed lead leaves the Open list")
    XCTAssertTrue(summary("l2").exists)
    app.buttons["All"].tap()
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["inbox-dismiss-l1"].exists)
  }

  @MainActor
  func testFailedDismissKeepsTheLeadPendingAndSaysSo() {
    launch("--profile-inbox-dismiss-fails")
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))

    app.buttons["inbox-dismiss-l1"].tap()

    let error = element("inbox-row-error-l1")
    XCTAssertTrue(error.waitForExistence(timeout: 5), "A failed dismiss must say so")
    XCTAssertTrue(error.label.contains("Couldn't dismiss this lead"))
    XCTAssertTrue(summary("l1").label.contains("Needs coach"), "The lead still looks pending")
    XCTAssertTrue(app.buttons["inbox-dismiss-l1"].isEnabled, "and can be tried again")
  }

  @MainActor
  func testLoadFailureShowsRetryAndRetryShowsTheLeads() {
    launch("--profile-inbox-load-fails-once")

    let retry = app.buttons["Retry"]
    XCTAssertTrue(retry.waitForExistence(timeout: 15), "A failed load offers Retry")
    XCTAssertTrue(app.staticTexts["Couldn't load your inbox"].exists)
    XCTAssertFalse(summary("l1").exists, "No list is shown after a failed load")

    retry.tap()
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 10))
  }

  @MainActor
  func testAssigningACoachMarksTheLeadTracked() {
    launch()
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))

    app.buttons["inbox-assign-l1"].tap()
    XCTAssertTrue(app.navigationBars["Assign to a coach"].waitForExistence(timeout: 5))
    let confirm = app.buttons["assign-confirm"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    XCTAssertFalse(confirm.isEnabled, "No coach chosen yet")

    app.buttons["assign-existing-coach"].tap()
    app.buttons["Jordan Hale"].tap()
    XCTAssertTrue(confirm.isEnabled)
    confirm.tap()

    XCTAssertTrue(app.navigationBars["Assign to a coach"].waitForNonExistence(timeout: 10))
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 5))
    XCTAssertTrue(summary("l1").label.contains("Tracked"))
    XCTAssertFalse(app.buttons["inbox-assign-l1"].exists)
  }

  @MainActor
  func testFailedAssignKeepsTheSheetOpenWithAnErrorAndTheLeadPending() {
    launch("--profile-inbox-assign-fails")
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))

    app.buttons["inbox-assign-l1"].tap()
    app.buttons["assign-existing-coach"].tap()
    app.buttons["Jordan Hale"].tap()
    app.buttons["assign-confirm"].tap()

    let error = element("assign-error")
    XCTAssertTrue(error.waitForExistence(timeout: 10), "A failed assign must say so")
    XCTAssertTrue(error.label.contains("Couldn't assign this lead"))
    XCTAssertTrue(app.navigationBars["Assign to a coach"].exists, "The sheet stays open to retry")

    app.buttons["Cancel"].tap()
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 5))
    XCTAssertTrue(summary("l1").label.contains("Needs coach"), "The lead is still pending")
  }

  @MainActor
  func testAccessibilitySizeStacksTheRowButtonsAtFullWidthAndAtLeast44pt() {
    launch("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))

    let assign = app.buttons["inbox-assign-l1"].frame
    let dismiss = app.buttons["inbox-dismiss-l1"].frame
    XCTAssertGreaterThanOrEqual(dismiss.minY, assign.maxY, "At accessibility sizes Dismiss stacks below Assign coach")
    XCTAssertEqual(dismiss.minX, assign.minX, accuracy: 1, "stacked buttons share a leading edge")
    XCTAssertGreaterThanOrEqual(assign.height, 44)
    XCTAssertGreaterThanOrEqual(dismiss.height, 44)
  }

  @MainActor
  func testAccessibilitySizeShowsTheSchoolPickerAsAPushedListSoTheValueIsNotTruncated() {
    launch("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL")
    XCTAssertTrue(summary("l1").waitForExistence(timeout: 15))
    app.buttons["inbox-assign-l1"].tap()
    XCTAssertTrue(app.navigationBars["Assign to a coach"].waitForExistence(timeout: 5))

    let school = element("assign-school")
    XCTAssertTrue(school.waitForExistence(timeout: 5))
    XCTAssertEqual(school.value as? String, "State University", "the lead's school is preselected")
    XCTAssertTrue(school.images["chevron.forward"].exists, "a navigation-link picker, whose value wraps instead of truncating")
    XCTAssertLessThanOrEqual(school.frame.maxX, app.frame.maxX, "the row fits the screen")

    school.tap()
    XCTAssertTrue(app.navigationBars["School"].waitForExistence(timeout: 5), "the choices open as a pushed list")
    XCTAssertTrue(app.buttons["State University"].isSelected)
  }
}
