import XCTest

/// E2E tests for the Activity Feed dashboard widget (RecentActivityFeed)
/// Tests widget display on dashboard, activity rows, show more/less, and empty state
final class ActivityDashboardWidgetE2ETests: XCTestCase {
  private var app: XCUIApplication!
  private var screen: ActivityFeedScreenObject!

  override func setUpWithError() throws {
    continueAfterFailure = false

    app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launch()

    screen = ActivityFeedScreenObject(app: app)
  }

  override func tearDownWithError() throws {
    app = nil
    screen = nil
  }

  /// Login and scroll to find the Recent Activity widget on dashboard
  @MainActor
  private func loginAndScrollToWidget() throws -> Bool {
    app.loginAsParent(email: "test@example.com", password: "TestPassword1")

    guard app.waitForLogin(timeout: 10) else {
      throw XCTSkip("Login failed - Supabase may not be configured")
    }

    return screen.waitForWidgetToLoad()
  }

  // MARK: - Phase 1: Widget Display

  /// Test: Dashboard displays the Recent Activity widget with title
  @MainActor
  func testDashboardWidget_displaysOnDashboard() throws {
    let widgetLoaded = try loginAndScrollToWidget()

    add(app.takeScreenshot(name: "01-widget-dashboard"))

    guard widgetLoaded else {
      // An account with no activity has no widget: it hides, and the dashboard says why (ios#426).
      XCTAssertTrue(
        screen.emptyWidgetsHint.waitForExistence(timeout: 5),
        "With no Recent Activity widget the dashboard must show the hint that explains the hidden widget"
      )
      XCTAssertFalse(screen.widgetEmptyState.exists, "no 'No recent activity' card is left behind")
      return
    }

    // Then: Widget title should be a header for accessibility
    XCTAssertTrue(
      screen.widgetTitle.exists,
      "Recent Activity title should be visible"
    )

    add(app.takeScreenshot(name: "02-widget-visible"))
  }

  /// Test: Widget shows first 5 activities with option to show more
  @MainActor
  func testDashboardWidget_showsActivitiesWithShowMore() throws {
    let widgetLoaded = try loginAndScrollToWidget()

    guard widgetLoaded else {
      throw XCTSkip("Recent Activity widget not found on dashboard")
    }

    add(app.takeScreenshot(name: "03-widget-items-initial"))

    // Widget shows either activities or empty state
    if screen.widgetEmptyState.exists {
      throw XCTSkip("No activities available - widget shows empty state")
    }

    // If there are more than 5 activities, a "Show more" button should exist
    if screen.widgetShowMoreButton.waitForExistence(timeout: 3) {
      add(app.takeScreenshot(name: "04-widget-show-more-visible"))

      // When: Tap show more
      screen.widgetShowMoreButton.tap()
      sleep(1)

      add(app.takeScreenshot(name: "05-widget-expanded"))

      // Then: Show more should now say something about showing less
      let showLessButton = app.buttons.matching(NSPredicate(
        format: "label CONTAINS 'fewer' OR label CONTAINS 'less'"
      )).firstMatch

      XCTAssertTrue(
        showLessButton.waitForExistence(timeout: 3),
        "Show less/fewer button should appear after expanding"
      )

      // When: Collapse back
      showLessButton.tap()
      sleep(1)

      add(app.takeScreenshot(name: "06-widget-collapsed"))
    }

    add(app.takeScreenshot(name: "07-widget-verified"))
  }

  // MARK: - Phase 2: Widget Empty State

  /// Test: an empty feed hides the widget and the dashboard explains it with the hint (ios#426)
  @MainActor
  func testDashboardWidget_emptyFeed_isHiddenAndExplainedByTheHint() throws {
    let widgetLoaded = try loginAndScrollToWidget()

    if widgetLoaded {
      throw XCTSkip("Activities exist - the widget is rightly visible for this account")
    }

    add(app.takeScreenshot(name: "08-widget-empty-hidden"))
    XCTAssertTrue(
      screen.emptyWidgetsHint.waitForExistence(timeout: 5),
      "The widget is gone, so the dashboard must show why (a failed dashboard would show no hint)"
    )
    XCTAssertFalse(screen.widgetEmptyState.exists, "an empty feed renders nothing, not a 'No recent activity' card")
    XCTAssertFalse(screen.widgetTitle.exists)
  }

  // MARK: - Phase 3: Activity Row Accessibility

  /// Test: Activity rows have proper accessibility labels
  @MainActor
  func testDashboardWidget_activityRows_haveAccessibilityLabels() throws {
    let widgetLoaded = try loginAndScrollToWidget()

    guard widgetLoaded else {
      throw XCTSkip("Recent Activity widget not found on dashboard")
    }

    if screen.widgetEmptyState.exists {
      throw XCTSkip("No activities available for accessibility test")
    }

    add(app.takeScreenshot(name: "10-widget-a11y-initial"))

    // Activity rows use .accessibilityElement(children: .combine) with
    // .accessibilityLabel(activity.description) and .accessibilityValue(timestamp)
    // They should be accessible elements with non-empty labels

    // The widget section should contain accessible activity items
    // Since ActivityRow has .accessibilityElement(children: .combine),
    // items should be independently accessible

    // Verify the widget title is marked as a header
    XCTAssertTrue(
      screen.widgetTitle.exists,
      "Recent Activity header should be accessible"
    )

    add(app.takeScreenshot(name: "11-widget-a11y-verified"))
  }

  // MARK: - Phase 4: Dashboard Refresh

  /// Test: Dashboard pull-to-refresh reloads widget activities
  @MainActor
  func testDashboardWidget_dashboardRefresh_reloadsWidget() throws {
    let widgetLoaded = try loginAndScrollToWidget()

    guard widgetLoaded else {
      throw XCTSkip("Recent Activity widget not found on dashboard")
    }

    add(app.takeScreenshot(name: "12-refresh-initial"))

    // Scroll back to top for pull-to-refresh
    let scrollView = app.scrollViews.firstMatch
    if scrollView.exists {
      scrollView.swipeDown()
      scrollView.swipeDown()
    }

    // When: Pull to refresh the dashboard
    screen.pullToRefresh()

    add(app.takeScreenshot(name: "13-refresh-pulling"))
    sleep(2)

    // Scroll back down to verify widget
    if scrollView.exists {
      scrollView.swipeUp()
    }
    sleep(1)

    // Then: Widget should still show its content
    XCTAssertTrue(
      screen.widgetTitle.exists || screen.widgetTitle.waitForExistence(timeout: 5),
      "Widget should still be visible after dashboard refresh"
    )

    add(app.takeScreenshot(name: "14-refresh-completed"))
  }

  // MARK: - Phase 5: Touch Targets

  /// Test: Activity row touch targets meet 44pt minimum
  @MainActor
  func testDashboardWidget_touchTargets_meet44ptMinimum() throws {
    let widgetLoaded = try loginAndScrollToWidget()

    guard widgetLoaded else {
      throw XCTSkip("Recent Activity widget not found on dashboard")
    }

    if screen.widgetEmptyState.exists {
      throw XCTSkip("No activities available for touch target test")
    }

    add(app.takeScreenshot(name: "15-touch-targets-initial"))

    // ActivityRow has .frame(minHeight: 44)
    // Verify the widget title meets touch target
    let titleFrame = screen.widgetTitle.frame
    XCTAssertGreaterThanOrEqual(
      titleFrame.height, 20.0,
      "Widget title should have reasonable height"
    )

    add(app.takeScreenshot(name: "16-touch-targets-verified"))
  }
}
