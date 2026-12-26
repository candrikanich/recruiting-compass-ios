import XCTest
@testable import TheRecruitingCompass

/// iPad push routing must open the same screen as iPhone's `MainTabView.navigate(to:)` (#429, #830).
final class SidebarRouteTests: XCTestCase {
  func testRecordPushesCarryTheirId() {
    XCTAssertEqual(SidebarRoute.route(for: .schoolDetail(id: "s1")), SidebarRoute(destination: .schools, recordId: "s1"))
    XCTAssertEqual(SidebarRoute.route(for: .coachDetail(id: "c1")), SidebarRoute(destination: .coaches, recordId: "c1"))
    XCTAssertEqual(
      SidebarRoute.route(for: .interactionDetail(id: "i1")), SidebarRoute(destination: .interactions, recordId: "i1"))
  }

  func testOfferAndEventPushesOpenTheDetail() {
    XCTAssertEqual(
      SidebarRoute.route(for: .offerDetail(id: "o1")),
      SidebarRoute(destination: .offers, morePath: [.offerDetail(offerId: "o1")]))
    XCTAssertEqual(
      SidebarRoute.route(for: .eventDetail(id: "e1")),
      SidebarRoute(destination: .calendar, morePath: [.eventDetail(eventId: "e1")]))
  }

  func testFamilyPushOpensFamilyManagement() {
    XCTAssertEqual(
      SidebarRoute.route(for: .familyManagement), SidebarRoute(destination: .settings, morePath: [.familyManagement]))
  }

  func testUnroutablePushOpensTheNotificationsList() {
    XCTAssertEqual(SidebarRoute.route(for: .notificationsList), SidebarRoute(destination: .notifications))
  }

  func testProfileContactOpensPlayerDetailsInbox() {
    XCTAssertEqual(
      SidebarRoute.route(for: .profileContacts),
      SidebarRoute(destination: .settings, morePath: [.playerDetailsInbox]))
  }

  func testLetterReminderOpensRecommendationLetters() {
    XCTAssertEqual(
      SidebarRoute.route(for: .recommendationLetters),
      SidebarRoute(destination: .documents, morePath: [.recommendationLetters]))
  }

  func testInboundDraftsPushOpensCoachEmails() {
    XCTAssertEqual(SidebarRoute.route(for: .inboundDraftsList), SidebarRoute(destination: .inboundDrafts))
  }
}
