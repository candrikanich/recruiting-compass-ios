import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// ios#426: a widget that loads its own feed must not tell the dashboard it is empty before the load has started,
/// or the dashboard hides the card and counts it for the unlock hint, then flashes it back in.
@MainActor
final class RecentActivityWidgetEmptinessTests: XCTestCase {
  nonisolated deinit {}

  /// Mounts the widget in a real window and returns every emptiness report it made while it appeared, in order.
  private func reportsOnAppear(feed: ActivityFeedViewModel?) -> [Bool?] {
    var reports: [Bool?] = []
    let widget = RecentActivityWidget(onEmptyChange: { reports.append($0) }, feed: feed)
      .environment(FamilyManager.shared)
    let host = UIHostingController(rootView: NavigationStack { widget })
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.rootViewController = host
    window.makeKeyAndVisible()
    host.view.layoutIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    window.isHidden = true
    return reports
  }

  func test_widgetThatLoadsItsOwnFeed_isNotReportedEmptyBeforeTheLoadStarts() throws {
    let reports = reportsOnAppear(feed: nil)

    let first = try XCTUnwrap(reports.first, "the widget reports once when it appears")
    XCTAssertNil(first, "an unstarted own feed is 'still loading' (nil), not 'empty' (true)")
    XCTAssertFalse(reports.contains { $0 == true }, "at no point before data arrives is it reported empty")
  }

  func test_widgetHandedAReadyEmptyFeed_isReportedEmptyStraightAway() throws {
    let reports = reportsOnAppear(feed: ActivityFeedViewModel())

    XCTAssertEqual(reports.first, .some(true), "a ready feed with nothing in it is genuinely empty")
  }

  /// The unit host has no active family, so the widget's own load fails at once. Once it has, the card must show
  /// that failure (message and Try again), not a spinner: a widget stuck in "unstarted" spins forever in the app,
  /// never shows entries and never hides when empty. Failed and unstarted both report nil, so only the card tells.
  func test_widgetThatLoadsItsOwnFeed_leavesTheUnstartedStateOnceTheLoadSettles() {
    XCTAssertNil(FamilyManager.shared.resolvedFamilyUnitId, "precondition: no active family, so the load fails")
    AccessibilityAutomation.require()
    let host = UIHostingController(
      rootView: NavigationStack { RecentActivityWidget().environment(FamilyManager.shared) })
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.rootViewController = host
    window.makeKeyAndVisible()
    host.view.layoutIfNeeded()
    defer { window.isHidden = true }

    var rendered = Set<String>()
    let deadline = Date().addingTimeInterval(2)
    repeat {
      RunLoop.main.run(until: Date().addingTimeInterval(0.1))
      rendered = []
      collectAccessibilityLabels(host.view, into: &rendered)
    } while !rendered.contains(failedMessage) && Date() < deadline

    XCTAssertTrue(rendered.contains(failedMessage), "a settled failed load shows its message, got \(rendered)")
    XCTAssertTrue(rendered.contains("Try again"), "the failed card offers Try again, got \(rendered)")
  }

  private let failedMessage = "Unable to load activities. Please sign in."

  /// Every accessibility label in the hosted tree.
  private func collectAccessibilityLabels(_ node: Any, into found: inout Set<String>) {
    guard let object = node as? NSObject else { return }
    if let label = object.accessibilityLabel, !label.isEmpty { found.insert(label) }
    let count = object.accessibilityElementCount()
    if count != NSNotFound, count > 0 {
      for index in 0..<count {
        if let child = object.accessibilityElement(at: index) { collectAccessibilityLabels(child, into: &found) }
      }
    }
    object.accessibilityElements?.forEach { collectAccessibilityLabels($0, into: &found) }
    (object as? UIView)?.subviews.forEach { collectAccessibilityLabels($0, into: &found) }
  }
}
