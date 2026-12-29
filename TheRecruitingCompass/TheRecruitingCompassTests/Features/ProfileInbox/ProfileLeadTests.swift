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

  func test_details_joinsWhatIsPresent() {
    XCTAssertEqual(
      InboxFixtures.lead(school: "State", program: "Soccer", title: "Head coach").details, "Head coach · Soccer · State")
    XCTAssertEqual(InboxFixtures.lead(school: "State", program: "Soccer").details, "Soccer · State")
    XCTAssertEqual(InboxFixtures.lead(school: "State", program: nil).details, "State")
    XCTAssertEqual(InboxFixtures.lead(school: nil, program: "Soccer").details, "Soccer")
    XCTAssertNil(InboxFixtures.lead(school: nil, program: nil).details)
    XCTAssertNil(InboxFixtures.lead(school: " ", program: "", title: " ").details)
  }

  func test_replyEmail_isNilWhenTheCoachLeftNone() {
    XCTAssertEqual(InboxFixtures.lead(email: " dana@state.edu ").replyEmail, "dana@state.edu")
    XCTAssertNil(InboxFixtures.lead(email: nil).replyEmail)
    XCTAssertNil(InboxFixtures.lead(email: " ").replyEmail)
  }

  func test_hasLongNote_matchesWebsThreshold() {
    XCTAssertFalse(InboxFixtures.lead(note: nil).hasLongNote)
    XCTAssertFalse(InboxFixtures.lead(note: String(repeating: "a", count: 140)).hasLongNote)
    XCTAssertTrue(InboxFixtures.lead(note: String(repeating: "a", count: 141)).hasLongNote)
    XCTAssertFalse(InboxFixtures.lead(note: "Hi\nCall\nCoach").hasLongNote)
    XCTAssertTrue(InboxFixtures.lead(note: "Hi\nCall me\nThursday\nCoach").hasLongNote)
  }
}
