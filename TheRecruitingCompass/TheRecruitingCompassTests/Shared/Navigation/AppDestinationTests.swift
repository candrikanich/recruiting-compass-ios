import XCTest
@testable import TheRecruitingCompass

final class AppDestinationTests: XCTestCase {
  func testAllCasesExist() {
    let allCases = AppDestination.allCases
    XCTAssertEqual(allCases.count, 17)
  }

  /// The same names and order on iPhone, iPad and web (#893, web#2367).
  @MainActor
  func testMenuNamesAndOrder() {
    func labels(_ section: AppDestination.SidebarSection) -> [String] {
      section.destinationsIgnoringFlags.map(\.label)
    }
    XCTAssertEqual(labels(.main), ["Home", "Schools", "Coaches", "Interactions"])
    XCTAssertEqual(
      labels(.recruiting),
      ["Timeline", "Calendar", "Offers", "Documents", "Performance", "Forwarded emails", "Shared items", "Analytics"])
  }

  func testMenuRowsUseTheSameNameOnBothLayouts() {
    for destination in AppDestination.allCases {
      guard let section = destination.moreSection else { continue }
      XCTAssertEqual(destination.label, section.title)
    }
  }

  /// Activity history opens from Home and Interactions, so it isn't a menu item on either layout.
  @MainActor
  func testActivityHistoryIsNotAMenuItem() {
    for section in AppDestination.SidebarSection.allCases {
      XCTAssertFalse(section.destinations(flags: nil).contains(.activity))
      XCTAssertFalse(section.destinationsIgnoringFlags.contains(.activity))
    }
    XCTAssertFalse(AppDestination.activity.isMenuItem)
  }

  func testSectionGrouping() {
    func items(_ section: AppDestination.SidebarSection) -> [AppDestination] {
      AppDestination.allCases.filter { $0.section == section }
    }
    XCTAssertEqual(items(.main), [.dashboard, .schools, .coaches, .interactions], "Main = the compact tab bar")
    XCTAssertEqual(
      items(.recruiting),
      [.timeline, .calendar, .offers, .documents, .performance, .inboundDrafts, .sharedItems, .analytics, .activity])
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

  func testMoreSectionMapsBackForNonTabDestinations() {
    let tabs: Set<AppDestination> = [.dashboard, .schools, .coaches, .interactions]
    for destination in AppDestination.allCases {
      XCTAssertEqual(destination.moreSection == nil, tabs.contains(destination), "\(destination)")
    }
  }
}
