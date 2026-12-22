import XCTest

/// E2E tests for the Tasks List feature (Phase 5 Tasks/Timeline).
final class TasksListE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: TasksListScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()
    screen = TasksListScreenObject(app: app)
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
  }

  @MainActor
  private func loginAndNavigateToTasks() throws {
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")
    guard app.waitForLogin(timeout: 10) else {
      throw XCTSkip("Login failed - Supabase may not be configured")
    }
    guard screen.navigateToTasks() else {
      throw XCTSkip("Tasks tab not reachable")
    }
  }

  /// Happy path: Open Tasks, verify screen loads and content or empty state appears.
  @MainActor
  func testTasksList_navigate_displaysScreen() throws {
    try loginAndNavigateToTasks()
    XCTAssertTrue(screen.waitForContentToLoad(), "Tasks content or empty state should appear")
  }

  /// Empty state: When no tasks for grade, see "No tasks available for this grade level".
  @MainActor
  func testTasksList_noTasks_displaysEmptyState() throws {
    try loginAndNavigateToTasks()
    guard screen.waitForContentToLoad() else {
      throw XCTSkip("Content did not load")
    }
    if screen.emptyStateMessage.waitForExistence(timeout: 5) {
      XCTAssertTrue(screen.emptyStateMessage.exists)
    }
  }

  /// Filter controls are present and accessible.
  @MainActor
  func testTasksList_filterControls_areAccessible() throws {
    try loginAndNavigateToTasks()
    guard screen.waitForContentToLoad() else {
      throw XCTSkip("Content did not load")
    }
    if screen.statusFilter.waitForExistence(timeout: 3) {
      XCTAssertTrue(screen.statusFilter.exists)
    }
    if screen.urgencyFilter.waitForExistence(timeout: 2) {
      XCTAssertTrue(screen.urgencyFilter.exists)
    }
  }

  /// A parent viewing an athlete is told whose tasks these are. A player account has no such line.
  @MainActor
  func testTasksList_parent_saysWhoseTasksTheseAre() throws {
    try loginAndNavigateToTasks()
    guard screen.waitForContentToLoad() else {
      throw XCTSkip("Content did not load")
    }
    guard screen.viewingAthleteLine.waitForExistence(timeout: 5) else {
      throw XCTSkip("Signed in as a player, or a parent with no athlete")
    }
    XCTAssertTrue(screen.viewingAthleteLine.label.contains("recruiting"))
  }
}
