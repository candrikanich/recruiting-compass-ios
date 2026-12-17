import XCTest
@testable import TheRecruitingCompass

final class AppDestinationTests: XCTestCase {
  func testAllCasesExist() {
    let allCases = AppDestination.allCases
    XCTAssertEqual(allCases.count, 17)
  }

  func testSectionGrouping() {
    let mainItems = AppDestination.allCases.filter { $0.section == .main }
    let moreItems = AppDestination.allCases.filter { $0.section == .more }
    let bottomItems = AppDestination.allCases.filter { $0.section == .bottom }

    XCTAssertEqual(mainItems.count, 6, "Main: dashboard, schools, coaches, interactions, timeline, events")
    XCTAssertEqual(moreItems.count, 7, "More: performance, offers, analytics, documents, deadlines, activity, inboundDrafts")
    XCTAssertEqual(bottomItems, [.notifications, .publicProfile, .settings, .helpCenter])
  }

  func testMainSectionOrder() {
    let mainItems = AppDestination.allCases.filter { $0.section == .main }
    XCTAssertEqual(mainItems, [.dashboard, .schools, .coaches, .interactions, .timeline, .events])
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
