import XCTest

final class SchoolDetailNavigationE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: SchoolDetailScreenObject!
  private var testUserSetup: TestUserSetup!
  private var testDataHelper: SchoolTestDataHelper!
  private var testUser: TestUser?
  private var testSchoolId: String?

  override func setUpWithError() throws {
    continueAfterFailure = false

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    let supabaseURL = E2ETestEnvironment.supabaseURL
    let supabaseKey = E2ETestEnvironment.supabaseAnonKey
    app.launch()

    screen = SchoolDetailScreenObject(app: app)
    testUserSetup = TestUserSetup(supabaseURL: supabaseURL, supabaseKey: supabaseKey)
    testDataHelper = SchoolTestDataHelper(supabaseURL: supabaseURL, supabaseKey: supabaseKey)
  }

  override func tearDownWithError() throws {
    // Cleanup test data
    Task {
      if let schoolId = testSchoolId {
        try? await testDataHelper?.deleteSchool(schoolId: schoolId)
      }
      if let userId = testUser?.id {
        try? await testUserSetup?.deleteTestUser(userId: userId)
      }
    }

    app = nil
    screen = nil
    testUserSetup = nil
    testDataHelper = nil
    testUser = nil
    testSchoolId = nil
  }

  // MARK: - Navigation Tests

  @MainActor
  func testNavigateToSchoolDetailFromList() async throws {
    // Setup: Create test user and school (use short name to avoid DB varchar limits)
    do {
      testUser = try await testUserSetup.createTestParent()
    } catch {
      throw XCTSkip("Skipping: test user creation failed — \(error.localizedDescription)")
    }
    do {
      testSchoolId = try await testDataHelper.createSchool(
        name: "E2E School",
        userId: testUser!.id,
        familyUnitId: testUser!.familyUnitId
      )
    } catch {
      throw XCTSkip("Skipping: test data creation failed — \(error.localizedDescription)")
    }

    // 1. Login as parent
    app.loginAsParent(email: testUser!.email, password: testUser!.password)
    XCTAssertTrue(app.waitForLogin(timeout: 10), "Should login successfully")

    add(app.takeScreenshot(name: "01-dashboard"))

    // 2. Navigate to Schools List and tap on school
    screen.navigateToSchoolDetailFromDashboard(schoolName: "E2E School")

    // 3. Verify School Detail screen appears
    XCTAssertTrue(screen.waitForSchoolToLoad(timeout: 10),
                  "School Detail should load successfully")

    add(app.takeScreenshot(name: "02-school-detail-loaded"))

    // 4. Verify navigation title
    XCTAssertTrue(screen.navigationTitle.exists,
                  "Navigation title 'School Details' should be visible")

    // 5. Verify favorite button visible
    XCTAssertTrue(screen.favoriteButton.exists,
                  "Favorite button should be visible")

    // 6. Verify status picker visible
    XCTAssertTrue(screen.statusPickerButton.exists,
                  "Status picker button should be visible")

    add(app.takeScreenshot(name: "03-school-detail-elements-verified"))
  }

  /// The inline live map is a static snapshot: no `Map` element, one tappable image that names the school.
  /// Runs as the seeded parent with a school inserted through the local-stack admin client.
  @MainActor
  func testSchoolDetail_showsStaticMapSnapshot_notLiveMap() async throws {
    try await assertStaticMapSnapshot(appearance: "light")
  }

  @MainActor
  func testSchoolDetail_showsStaticMapSnapshot_inDarkMode() async throws {
    app.terminate()
    app.launchArguments += ["-AppleInterfaceStyle", "Dark"]
    app.launch()
    try await assertStaticMapSnapshot(appearance: "dark")
  }

  @MainActor
  private func assertStaticMapSnapshot(appearance: String) async throws {
    let admin = try E2EAdminClient()
    let schoolName = "E2E Map School"
    let userId = try await admin.userId(email: "test@example.com")
    let familyUnitId = try await admin.familyUnitId(userId: userId)
    let schoolId = try await admin.insertSchoolWithCoordinate(
      userId: userId, familyUnitId: familyUnitId, name: schoolName, location: "Winston-Salem, NC",
      latitude: 36.133, longitude: -80.277)
    addTeardownBlock { try? await admin.deleteSchool(id: schoolId) }

    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    XCTAssertTrue(app.waitForLogin(timeout: 10), "Should login successfully")
    XCTAssertTrue(MainTabNavigator(app: app).goTo(.schools), "Schools tab should open")
    screen.navigateToSchoolDetailFromList(schoolName: schoolName)
    XCTAssertTrue(screen.waitForSchoolToLoad(timeout: 10), "School Detail should load successfully")

    let snapshot = app.buttons["school-map-snapshot"]
    for _ in 0..<8 where !snapshot.exists { app.swipeUp() }
    XCTAssertTrue(snapshot.waitForExistence(timeout: 10), "Static map snapshot should be on school detail")
    XCTAssertTrue(snapshot.label.contains(schoolName), "VoiceOver label names the school")
    XCTAssertTrue(snapshot.label.contains("Winston-Salem, NC"), "VoiceOver label reads the location")
    XCTAssertEqual(app.maps.count, 0, "No live Map should be built on school detail")
    add(app.takeScreenshot(name: "04-school-detail-map-snapshot-\(appearance)"))
  }
}
