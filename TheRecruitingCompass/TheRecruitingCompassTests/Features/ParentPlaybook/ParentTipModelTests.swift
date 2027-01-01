import XCTest
@testable import TheRecruitingCompass

final class ParentTipModelTests: XCTestCase {
  private func member(_ role: String, userId: String = "u1") -> FamilyMember {
    FamilyMember(id: "m-\(userId)", userId: userId, familyUnitId: "f1", role: role, addedAt: nil, user: nil)
  }

  private func tip(linkingTo webRoute: String) -> ParentTip {
    ParentTip(id: "t", body: "b", link: .init(label: "l", to: webRoute))
  }

  func test_eachOfTheThreeWebLinks_opensItsScreen() {
    let expected: [(String, SidebarRoute)] = [
      ("/schools", SidebarRoute(destination: .schools)),
      ("/calendar", SidebarRoute(destination: .calendar)),
      ("/settings/communication-templates", SidebarRoute(destination: .settings, morePath: [.communicationTemplates]))
    ]
    for (webRoute, route) in expected {
      XCTAssertEqual(tip(linkingTo: webRoute).destination?.route, route, webRoute)
    }
    XCTAssertEqual(ParentTipDestination.allCases.count, expected.count)
  }

  func test_anUnknownLinkOrNoLink_hasNoDestination() {
    for webRoute in ["/timeline", "/schools/123", "schools", ""] {
      XCTAssertNil(tip(linkingTo: webRoute).destination, webRoute)
    }
    XCTAssertNil(ParentTip(id: "t", body: "b", link: nil).destination)
  }

  /// A screen only a tip leads to would name the tip in analytics.
  func test_theTemplatesScreenATipOpens_recordsNoScreenName() {
    XCTAssertNil(MorePath.communicationTemplates.screenName)
    XCTAssertEqual(MorePath.parentPlaybook.screenName, "parentPlaybook")
  }

  func test_onlyAParentViewingAnAthlete_hasATipAthlete() {
    let parent = member("parent", userId: "p")
    let athlete = member("player", userId: "a")

    XCTAssertEqual(ParentPlaybookAccess.athleteId(member: parent, selectedAthlete: athlete), "a")
    XCTAssertNil(ParentPlaybookAccess.athleteId(member: parent, selectedAthlete: nil))
    XCTAssertNil(ParentPlaybookAccess.athleteId(member: parent, selectedAthlete: member("parent", userId: "p2")))
    XCTAssertNil(ParentPlaybookAccess.athleteId(member: athlete, selectedAthlete: athlete))
    XCTAssertNil(ParentPlaybookAccess.athleteId(member: nil, selectedAthlete: athlete))
  }

  func test_parentIsTheFamilyRowsSayWhenLoaded_elseTheAccountRole() {
    XCTAssertTrue(ParentPlaybookAccess.isParent(member: member("parent"), role: .player))
    XCTAssertFalse(ParentPlaybookAccess.isParent(member: member("player"), role: .parent))
    XCTAssertTrue(ParentPlaybookAccess.isParent(member: nil, role: .parent))
    XCTAssertFalse(ParentPlaybookAccess.isParent(member: nil, role: .player))
    XCTAssertFalse(ParentPlaybookAccess.isParent(member: nil, role: nil))
  }
}
