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

  /// Compact tab bars get the main tabs plus More and nothing else, so the system never adds its own
  /// overflow list around the app's More menu.
  func testCompactLayoutHasNoSecondaryTabs() {
    XCTAssertEqual(RootTab.secondarySections(showsSidebar: false), [])
  }

  func testSidebarListsEverySecondarySection() {
    XCTAssertEqual(RootTab.secondarySections(showsSidebar: true), [.recruiting, .account, .support])
  }

  func testScreenNamesMatchAnalyticsNames() {
    XCTAssertEqual(RootTab.destination(.notifications).screenName, MoreMenuSection.notifications.rawValue)
    XCTAssertEqual(RootTab.more.screenName, AppTab.more.screenName)
  }

  // MARK: - Search tab (#836)

  func testCompactTabBarGivesInteractionsSlotToSearch() {
    let main = AppDestination.SidebarSection.main.destinationsIgnoringFlags
    XCTAssertEqual(RootTab.tabDestinations(main, showsSidebar: false), [.dashboard, .schools, .coaches])
    XCTAssertEqual(RootTab.tabDestinations(main, showsSidebar: true), [.dashboard, .schools, .coaches, .interactions])
  }

  func testInteractionsMovesIntoMoreOnCompact() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.destination(.interactions), toSidebar: false, moreSection: nil, morePath: &path)
    XCTAssertEqual(tab, .more)
    XCTAssertEqual(path, [.section(.interactions)])
  }

  func testInteractionsOpenInMoreBecomesItsSidebarItem() {
    var path: [MorePath] = []
    XCTAssertEqual(
      RootTab.adapted(.more, toSidebar: true, moreSection: .interactions, morePath: &path), .destination(.interactions))
  }

  func testSearchStaysSelectedAcrossLayouts() {
    var path: [MorePath] = []
    XCTAssertEqual(RootTab.adapted(.search, toSidebar: true, moreSection: nil, morePath: &path), .search)
    XCTAssertEqual(RootTab.adapted(.search, toSidebar: false, moreSection: nil, morePath: &path), .search)
    XCTAssertEqual(RootTab.search.screenName, "search")
  }

  @MainActor
  func testMoreMenuListsInteractionsFirstUnderRecruiting() {
    XCTAssertEqual(MoreMenuView.items(in: .recruiting, flags: nil).first, .interactions)
    XCTAssertFalse(MoreMenuView.items(in: .account, flags: nil).contains(.interactions))
  }
}
