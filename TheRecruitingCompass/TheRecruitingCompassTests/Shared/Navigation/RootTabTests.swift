import XCTest
@testable import TheRecruitingCompass

/// A size-class change (iPhone Duo fold, iPad Split View) must keep the person's place (#830, #220).
final class RootTabTests: XCTestCase {
  func testSidebarOnlyDestinationMovesIntoMoreOnCompact() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.destination(.calendar), toSidebar: false, moreSection: nil, morePath: &path)
    XCTAssertEqual(tab, .more)
    XCTAssertEqual(path, [.section(.calendar)])
  }

  func testMainTabStaysPutOnCompact() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.destination(.coaches), toSidebar: false, moreSection: nil, morePath: &path)
    XCTAssertEqual(tab, .destination(.coaches))
    XCTAssertEqual(path, [])
  }

  func testOpenMoreSectionBecomesItsSidebarItem() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.more, toSidebar: true, moreSection: .calendar, morePath: &path)
    XCTAssertEqual(tab, .destination(.calendar))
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

  // MARK: - Search entry point

  /// One way into search per layout: the sidebar has a Search item, compact widths a Dashboard header button,
  /// so the phone tab bar keeps Interactions and stays at five items without the system overflow list (#848).
  func testSearchIsASidebarItemAndOnlyAHeaderButtonOnCompact() {
    XCTAssertTrue(RootTab.hasSearchTab(showsSidebar: true))
    XCTAssertFalse(RootTab.hasSearchTab(showsSidebar: false))
  }

  func testInteractionsStaysATabOnCompact() {
    var path: [MorePath] = []
    let tab = RootTab.adapted(.destination(.interactions), toSidebar: false, moreSection: nil, morePath: &path)
    XCTAssertEqual(tab, .destination(.interactions))
    XCTAssertEqual(path, [])
  }

  func testSearchStaysSelectedInSidebar() {
    var path: [MorePath] = []
    XCTAssertEqual(RootTab.adapted(.search, toSidebar: true, moreSection: nil, morePath: &path), .search)
    XCTAssertEqual(RootTab.search.screenName, "search")
  }

  /// Compact widths have no Search tab, so a selected sidebar Search item lands on Dashboard, where the button is.
  func testSearchFallsBackToDashboardOnCompact() {
    var path: [MorePath] = []
    XCTAssertEqual(RootTab.adapted(.search, toSidebar: false, moreSection: nil, morePath: &path), .destination(.dashboard))
  }

  @MainActor
  func testMoreMenuHasNoInteractionsRow() {
    for section in AppDestination.SidebarSection.allCases {
      XCTAssertFalse(section.destinations(flags: nil).compactMap(\.moreSection).contains { $0.rawValue == "interactions" })
    }
  }

  // MARK: - Switching athlete (#892)

  func testSwitchingAthleteOnTimelineStaysOnTimeline() {
    let phone = RootPlace(selection: .more, morePath: [.section(.timeline)])
    XCTAssertEqual(phone.afterFamilySwitch(), phone)
    let sidebar = RootPlace(selection: .destination(.timeline))
    XCTAssertEqual(sidebar.afterFamilySwitch(), sidebar)
  }

  func testSwitchingAthleteAnywhereElseStartsOnTheDashboard() {
    let places = [
      RootPlace(selection: .more, morePath: [.section(.calendar), .eventDetail(eventId: "previous-family")]),
      RootPlace(selection: .more, morePath: [.familyManagement]),
      RootPlace(selection: .more),
      RootPlace(selection: .destination(.schools)),
      // Left open behind another tab.
      RootPlace(selection: .destination(.schools), morePath: [.section(.timeline)])
    ]
    for place in places {
      XCTAssertEqual(place.afterFamilySwitch(), RootPlace(), "\(place)")
    }
  }
}
