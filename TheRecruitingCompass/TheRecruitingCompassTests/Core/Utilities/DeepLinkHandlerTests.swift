import XCTest
@testable import TheRecruitingCompass

@MainActor
final class DeepLinkHandlerTests: XCTestCase {
  nonisolated deinit {}

  func testValidResetPasswordURL() {
    let url = URL(string: "recruiting-compass://reset-password?token=abc123")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .resetPassword(token: "abc123"))
  }

  func testMissingToken() {
    let url = URL(string: "recruiting-compass://reset-password")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .unknown)
  }

  func testEmptyToken() {
    let url = URL(string: "recruiting-compass://reset-password?token=")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .unknown)
  }

  func testWrongScheme() {
    let url = URL(string: "https://reset-password?token=abc123")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .unknown)
  }

  func testWrongHost() {
    let url = URL(string: "recruiting-compass://verify-email?token=abc123")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .unknown)
  }

  func testTokenWithSpecialCharacters() {
    let url = URL(string: "recruiting-compass://reset-password?token=abc-123_def.456")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .resetPassword(token: "abc-123_def.456"))
  }

  func testMultipleQueryParams() {
    let url = URL(string: "recruiting-compass://reset-password?token=abc123&extra=value")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .resetPassword(token: "abc123"))
  }

  func testTokenOnlyNoQueryParamName() {
    let url = URL(string: "recruiting-compass://reset-password?abc123")!
    let route = DeepLinkHandler.parse(url)
    XCTAssertEqual(route, .unknown)
  }

  func testNextUpLinks_pinnedSpelling_openEveryDestination() {
    let links: [String: NextUpDestination] = [
      "add-school": .addSchool, "coaches": .coaches, "settings": .settings, "timeline": .timeline,
      "events": .events, "log-interaction": .logInteraction, "video-links": .videoLinks,
      "metrics": .metrics
    ]
    for (name, destination) in links {
      let url = URL(string: "recruiting-compass://next-up/\(name)")!
      XCTAssertEqual(DeepLinkHandler.parse(url), .nextUp(destination), name)
      XCTAssertEqual(DeepLinkHandler.url(for: destination), url)
    }
  }

  func testNextUpTaskLink_opensThatTask() {
    let id = "3f2b8c1e-0a4d-4c55-9a7e-5d1f6b2c8e90"
    let url = URL(string: "recruiting-compass://next-up/timeline?task=\(id)")!
    XCTAssertEqual(DeepLinkHandler.url(for: .task(id: id)), url)
    XCTAssertEqual(DeepLinkHandler.parse(url), .nextUp(.task(id: id)))
  }

  func testNextUpAddCoachLink_opensTheFormOnThatSchool() {
    let form = URL(string: "recruiting-compass://next-up/add-coach")!
    let onSchool = URL(string: "recruiting-compass://next-up/add-coach?school=3f2b8c1e-0a4d")!
    XCTAssertEqual(DeepLinkHandler.url(for: .addCoach(schoolId: nil)), form)
    XCTAssertEqual(DeepLinkHandler.parse(form), .nextUp(.addCoach(schoolId: nil)))
    XCTAssertEqual(DeepLinkHandler.url(for: .addCoach(schoolId: "3f2b8c1e-0a4d")), onSchool)
    XCTAssertEqual(DeepLinkHandler.parse(onSchool), .nextUp(.addCoach(schoolId: "3f2b8c1e-0a4d")))
    let unusable = URL(string: "recruiting-compass://next-up/add-coach?school=../x")!
    XCTAssertEqual(DeepLinkHandler.parse(unusable), .nextUp(.addCoach(schoolId: nil)))
  }

  func testNextUpTaskLink_unusableTask_stillOpensTimeline() {
    for query in ["?task=", "?task", "?task=a%20b", "?task=../x", "?other=1"] {
      let url = URL(string: "recruiting-compass://next-up/timeline\(query)")!
      XCTAssertEqual(DeepLinkHandler.parse(url), .nextUp(.timeline), query)
    }
    XCTAssertEqual(DeepLinkHandler.parse(URL(string: "recruiting-compass://next-up/coaches?task=t1")!), .nextUp(.coaches))
  }

  func testNextUpLinks_anythingElseIsUnknown() {
    for link in [
      "recruiting-compass://next-up", "recruiting-compass://next-up/", "recruiting-compass://next-up/logout",
      "recruiting-compass://next-up/timeline/extra", "https://myrecruitingcompass.com/next-up/timeline"
    ] {
      XCTAssertEqual(DeepLinkHandler.parse(URL(string: link)!), .unknown, link)
    }
  }

  func testJoinUniversalLinkParsesToJoinInvite() {
    let url = URL(string: "https://myrecruitingcompass.com/join?token=abc123")!
    XCTAssertEqual(DeepLinkHandler.parse(url), .joinInvite(token: "abc123"))
  }

  func testGuardianClaimUniversalLink() {
    let url = URL(string: "https://myrecruitingcompass.com/guardian/claim/abc123")!
    XCTAssertEqual(DeepLinkHandler.parse(url), .guardianClaim(token: "abc123"))
  }

  func testLegacyInvitePathIsUnknown() {
    let url = URL(string: "https://myrecruitingcompass.com/invite/abc123")!
    XCTAssertEqual(DeepLinkHandler.parse(url), .unknown)
  }
}
