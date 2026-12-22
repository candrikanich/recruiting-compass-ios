import XCTest

/// Events, Offers and Documents open their record with a zoom from the tapped row. Right after the tap the bar
/// must already be the detail's own: no list toolbar button, and (events) the actions menu joins once settled.
/// Runs with animations on so the zoom really plays. Signs in, so run it only against the local stack (scripts/e2e/nightly-local.sh). Each test attaches a burst of
/// screenshots taken straight after the tap, the first frames of the push.
final class MoreMenuZoomPushE2ETests: XCTestCase {
  private var app: XCUIApplication!

  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    E2ETestEnvironment.configure(app, animated: true)
    app.launch()
  }

  override func tearDownWithError() throws {
    app = nil
  }

  @MainActor
  private func signIn(thenOpen section: String) throws {
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    guard app.waitForLogin(timeout: 20) else { throw XCTSkip("Login failed - Supabase may not be configured") }
    guard MainTabNavigator(app: app).goToMoreSection(section) else { throw XCTSkip("\(section) not reachable") }
  }

  @MainActor
  private func attachFrames(_ name: String, count: Int = 6) {
    for frame in 1...count { add(app.takeScreenshot(name: "\(name)-frame-\(frame)")) }
  }

  @MainActor
  func test_eventDetail_afterZoomPush_navBarIsTheDetailsOwn() throws {
    try signIn(thenOpen: "Calendar")
    // Deadlines share the list, so find the event row by its "<type>: <name>, <date>, <status>" label.
    let row = app.buttons.matching(NSPredicate(
      format: "label CONTAINS ': ' AND (label ENDSWITH 'registered' OR label ENDSWITH 'Registered' OR label ENDSWITH 'Attended')"
    )).firstMatch
    for _ in 0..<5 where !(row.waitForExistence(timeout: 3) && row.isHittable) { app.swipeUp() }
    guard row.exists else { throw XCTSkip("No events seeded") }
    row.tap()
    XCTAssertFalse(app.buttons["Event actions"].exists, "The actions menu must not join the bar mid-push")
    attachFrames("event-push")

    XCTAssertTrue(app.navigationBars.buttons.firstMatch.waitForExistence(timeout: 10), "Back button should be in the bar")
    XCTAssertFalse(app.buttons["Add to calendar"].exists, "The list's add button must not show on the detail")
    XCTAssertTrue(
      app.buttons["Event actions"].waitForExistence(timeout: 10),
      "Event actions menu should join the bar once the push has settled"
    )
  }

  @MainActor
  func test_offerDetail_afterZoomPush_navBarIsTheDetailsOwn() throws {
    try signIn(thenOpen: "Offers")
    let card = app.otherElements.matching(NSPredicate(format: "identifier BEGINSWITH 'offer_card_'")).firstMatch
    guard card.waitForExistence(timeout: 15) else { throw XCTSkip("No offers seeded") }
    // The card's centre can land on the selection circle; the title area opens the detail.
    card.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.25)).tap()
    attachFrames("offer-push")

    XCTAssertTrue(app.navigationBars["Offer details"].waitForExistence(timeout: 10), "Offer details bar should show")
    XCTAssertTrue(app.navigationBars.buttons.firstMatch.exists, "Back button should be in the bar")
    XCTAssertFalse(app.buttons["Log new offer"].exists, "The list's add button must not show on the detail")
  }

  @MainActor
  func test_documentViewer_afterZoomOpen_showsTheViewer() throws {
    try signIn(thenOpen: "Documents")
    guard DocumentViewerScreenObject(app: app).tapFirstDocumentCard() else { throw XCTSkip("No documents seeded") }
    attachFrames("document-open")

    XCTAssertTrue(
      app.buttons["document-viewer-close"].waitForExistence(timeout: 10)
        || app.buttons["Close document viewer"].exists,
      "The viewer should open over the list"
    )
  }
}
