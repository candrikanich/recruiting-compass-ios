import XCTest
@testable import TheRecruitingCompass

/// A size-class change (iPhone Duo fold, iPad Split View) must keep the person's place (#830, #220).
final class RootTabTests: XCTestCase {
  func testSidebarOnlyDestinationMovesIntoMoreOnCompact() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.destination(.events), toSidebar: false, moreSection: nil, morePath: &path)
    XCTAssertEqual(tab, .more)
    XCTAssertEqual(path, [.section(.events)])
  }

  func testMainTabStaysPutOnCompact() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.destination(.coaches), toSidebar: false, moreSection: nil, morePath: &path)
    XCTAssertEqual(tab, .destination(.coaches))
    XCTAssertEqual(path, [])
  }

  func testOpenMoreSectionBecomesItsSidebarItem() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.more, toSidebar: true, moreSection: .deadlines, morePath: &path)
    XCTAssertEqual(tab, .destination(.deadlines))
  }

  func testMoreMenuRootFallsBackToDashboardInSidebar() {
    var path: [MorePath] = []
    XCTAssertEqual(RootTab.adapted(.more, toSidebar: true, moreSection: nil, morePath: &path), .destination(.dashboard))
  }

  func testScreenNamesMatchAnalyticsNames() {
    XCTAssertEqual(RootTab.destination(.notifications).screenName, MoreMenuSection.notifications.rawValue)
    XCTAssertEqual(RootTab.more.screenName, AppTab.more.screenName)
  }
}
