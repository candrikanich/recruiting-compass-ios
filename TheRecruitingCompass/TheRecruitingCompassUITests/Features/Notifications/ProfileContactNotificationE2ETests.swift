import XCTest

/// Tapping a `profile_contact` notification (web#2251 / ios#824) opens the Public profile screen, the iOS
/// stand-in for web's player details Inbox tab. Seeds the row with the service-role key, so it needs the local
/// stack: run through `scripts/e2e/nightly-local.sh --only-testing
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
  func testTappingProfileContactNotificationOpensPublicProfile() async throws {
    let user = try await testUserSetup.createTestParent()
    testUser = user
    try await admin.insertProfileContactNotification(userId: user.id, title: "New contact from a coach")

    app.loginAsParent(email: user.email, password: user.password)
    XCTAssertTrue(app.waitForLogin(timeout: 10), "Should log in")

    screen.navigateToNotifications()
    XCTAssertTrue(screen.waitForContentToLoad(), "The seeded notification should be listed")
    screen.tapNotification(atIndex: 0)

    XCTAssertTrue(
      app.navigationBars["Public profile"].waitForExistence(timeout: 10),
      "Tapping a profile_contact notification should open the Public profile screen"
    )
    XCTAssertFalse(screen.navigationTitle.exists, "The notifications list should no longer be the top screen")
  }
}
