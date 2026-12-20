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
}
