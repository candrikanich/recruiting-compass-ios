import XCTest

/// Tapping a `profile_contact` notification (web#2251, ios#828) opens Player details on its Inbox tab, where the
/// seeded lead can be dismissed. Seeds rows with the service-role key and calls the web API, so it needs the local
/// stack and `TEST_RUNNER_E2E_API_BASE_URL`: run through `scripts/e2e/nightly-local.sh --only-testing
/// TheRecruitingCompassUITests/ProfileContactNotificationE2ETests`.
final class ProfileContactNotificationE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: NotificationsScreenObject!
  private var admin: E2EAdminClient!
  private var testUserSetup: TestUserSetup!
  private var testUser: TestUser?

  override func setUpWithError() throws {
    continueAfterFailure = false
    admin = try E2EAdminClient()
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
    screen = NotificationsScreenObject(app: app)
    testUserSetup = TestUserSetup(
      supabaseURL: E2ETestEnvironment.supabaseURL, supabaseKey: E2ETestEnvironment.supabaseAnonKey)
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
    admin = nil
    testUserSetup = nil
    testUser = nil
  }

  @MainActor
  func testTappingProfileContactNotificationOpensTheInboxAndTheLeadCanBeDismissed() async throws {
    try E2ETestEnvironment.requireAPIBaseURL()
    let user = try await testUserSetup.createTestParent()
    testUser = user
    try await admin.insertProfileContactNotification(userId: user.id, title: "New contact from a coach")
    try await admin.insertProfileContact(familyUnitId: user.familyUnitId, coachName: "Dana Reyes")

    app.loginAsParent(email: user.email, password: user.password)
    XCTAssertTrue(app.waitForLogin(timeout: 10), "Should log in")

    screen.navigateToNotifications()
    XCTAssertTrue(screen.waitForContentToLoad(), "The seeded notification should be listed")
    screen.tapNotification(atIndex: 0)

    XCTAssertTrue(
      app.navigationBars["Athlete profile"].waitForExistence(timeout: 10),
      "Tapping a profile_contact notification should open the athlete profile"
    )
    let lead = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH 'inbox-summary-'")).firstMatch
    XCTAssertTrue(lead.waitForExistence(timeout: 15), "The Inbox tab should list the seeded lead")
    XCTAssertTrue(lead.label.contains("Dana Reyes"))
    XCTAssertTrue(lead.label.contains("Needs coach"))

    let dismiss = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inbox-dismiss-'")).firstMatch
    dismiss.tap()
    XCTAssertTrue(lead.waitForNonExistence(timeout: 10), "A dismissed lead leaves the Open list")
  }
}
