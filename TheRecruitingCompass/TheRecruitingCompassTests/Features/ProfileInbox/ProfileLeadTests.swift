import XCTest
@testable import TheRecruitingCompass

final class ProfileLeadTests: XCTestCase {
  func test_decodesTheContactsRouteResponse() throws {
    let json = #"""
    {"leads":[{"id":"a1","type":"interest","coach_name":"Dana Reyes","coach_email":null,"coach_title":"Head coach",
    "school_name":"State University","program":"Soccer","note":null,"matched_coach_id":null,"status":"resolved",
    "interaction_id":"i9","created_at":"2026-12-18T12:00:00.123456+00:00"}],
    "counts":{"interestThisMonth":3,"contactThisMonth":1,"totalThisMonth":4}}
    """#
    let inbox = try JSONDecoder().decode(ProfileInbox.self, from: Data(json.utf8))

    XCTAssertEqual(inbox.counts, ProfileContactCounts(interestThisMonth: 3, contactThisMonth: 1, totalThisMonth: 4))
    let lead = try XCTUnwrap(inbox.leads.first)
    XCTAssertEqual(lead.type, .interest)
    XCTAssertEqual(lead.status, .resolved)
    XCTAssertEqual(lead.interactionId, "i9")
    XCTAssertEqual(lead.coachName, "Dana Reyes")
    XCTAssertNil(lead.note)
  }

  func test_programAndSchool_joinsWhatIsPresent() {
    XCTAssertEqual(InboxFixtures.lead(school: "State", program: "Soccer").programAndSchool, "Soccer · State")
    XCTAssertEqual(InboxFixtures.lead(school: "State", program: nil).programAndSchool, "State")
    XCTAssertEqual(InboxFixtures.lead(school: nil, program: "Soccer").programAndSchool, "Soccer")
    XCTAssertNil(InboxFixtures.lead(school: nil, program: nil).programAndSchool)
    XCTAssertNil(InboxFixtures.lead(school: " ", program: "").programAndSchool)
  }
}
