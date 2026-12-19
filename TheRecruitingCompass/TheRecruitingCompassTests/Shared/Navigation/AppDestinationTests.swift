import XCTest
@testable import TheRecruitingCompass

final class AppDestinationTests: XCTestCase {
  func testAllCasesExist() {
    let allCases = AppDestination.allCases
    XCTAssertEqual(allCases.count, 17)
  }

  func testSectionGrouping() {
    func items(_ section: AppDestination.SidebarSection) -> [AppDestination] {
      AppDestination.allCases.filter { $0.section == section }
    }
    XCTAssertEqual(items(.main), [.dashboard, .schools, .coaches, .interactions], "Main = the compact tab bar")
    XCTAssertEqual(
      items(.recruiting),
      [.timeline, .events, .deadlines, .documents, .offers, .performance, .analytics, .activity, .inboundDrafts])
    XCTAssertEqual(items(.account), [.notifications, .publicProfile, .settings])
    XCTAssertEqual(items(.support), [.helpCenter])
  }

  /// HIG tab-bars: keep five or fewer tabs so compact and regular widths stay consistent.
  func testCompactTabBarHasFiveOrFewerItemsIncludingMore() {
    XCTAssertLessThanOrEqual(AppDestination.SidebarSection.main.destinationsIgnoringFlags.count + 1, 5)
  }

  func testEachCaseHasLabel() {
    for destination in AppDestination.allCases {
      XCTAssertFalse(destination.label.isEmpty, "\(destination) missing label")
    }
  }

  func testEachCaseHasSystemImage() {
    for destination in AppDestination.allCases {
      XCTAssertFalse(destination.systemImage.isEmpty, "\(destination) missing systemImage")
    }
  }

  func testIdentifiable() {
    let ids = Set(AppDestination.allCases.map(\.id))
    XCTAssertEqual(ids.count, AppDestination.allCases.count, "IDs must be unique")
  }

  /// Parity with the iPhone More menu (#830): every More row must have a sidebar item, or iPad can't reach it.
  func testEveryMoreMenuSectionHasASidebarItem() {
    for section in MoreMenuSection.allCases {
      XCTAssertNotNil(AppDestination(rawValue: section.rawValue), "\(section) has no iPad sidebar item")
    }
  }

  /// Interactions has a More row too: on compact widths Search takes its tab (#836).
  func testMoreSectionMapsBackForNonTabDestinations() {
    let tabs: Set<AppDestination> = [.dashboard, .schools, .coaches]
    for destination in AppDestination.allCases {
      XCTAssertEqual(destination.moreSection == nil, tabs.contains(destination), "\(destination)")
    }
  }
}
