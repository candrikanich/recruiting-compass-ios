import XCTest
@testable import TheRecruitingCompass

/// Runs the same cases as web's `eventIntro.spec.ts`, so both platforms write an athlete the same message.
final class EventIntroTests: XCTestCase {
  nonisolated deinit {}

  private struct Fixture: Decodable {
    struct Message: Decodable, Equatable { let subject, body: String; let required: [String] }
    struct Situation: Decodable { let attendance, contact: String; let followUp: Bool }
    struct Case: Decodable {
      let name: String
      let situation: Situation
      let without: [String]
      let values: [String: String]
      let expected: Message
    }
    struct Noun: Decodable { let sport, position, expected: String }
    let message: Message
    let profile: [String: String]
    let cases: [Case]
    let nouns: [Noun]
  }

  private func fixture() throws -> Fixture {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "event-intro-cases", withExtension: "json"),
      "event-intro-cases.json missing from the test bundle")
    return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
  }

  /// As the composer does it: a required blank keeps its phrase and holds the send.
  private func render(_ situation: EventIntroSituation, _ values: [String: String], _ message: Fixture.Message) -> Fixture.Message {
    let settled = AssembledMessage(subject: message.subject, body: message.body, requiredVariables: message.required)
      .settled(AssembledMessage.eventIntroWording(situation, resolved: values))
    let required = Set(settled.requiredVariables)
    func clean(_ text: String) -> String {
      TemplateResolver.renderClean(
        TemplateResolver.applyOptionalSegments(text, values: values, requiredKeys: required), values: values, requiredKeys: required)
    }
    return .init(subject: clean(settled.subject), body: clean(settled.body), required: settled.requiredVariables)
  }

  func test_messages_readTheSameAsWeb() throws {
    let fixture = try fixture()
    XCTAssertGreaterThan(fixture.cases.count, 15)
    for testCase in fixture.cases {
      let values = fixture.profile.merging(testCase.values) { $1 }.filter { !testCase.without.contains($0.key) }
      let situation = EventIntroSituation(
        attendance: try XCTUnwrap(SchoolAttendance(rawValue: testCase.situation.attendance)),
        contact: try XCTUnwrap(ContactStatus(rawValue: testCase.situation.contact)), followUp: testCase.situation.followUp)
      XCTAssertEqual(render(situation, values, fixture.message), testCase.expected, testCase.name)
    }
  }

  func test_nouns_matchWeb() throws {
    let nouns = try fixture().nouns
    XCTAssertGreaterThan(nouns.count, 10)
    for noun in nouns {
      XCTAssertEqual(AthleteNoun.noun(sport: noun.sport, position: noun.position), noun.expected, "\(noun.sport), \(noun.position)")
    }
  }

  func test_article_followsTheSound() {
    for expected in [
      "a 2028 SS", "a wrestler", "a utility", "a P", "a C", "a 1B/3B", "a DH", "a QB", "an SS/3B", "an OF", "an IF/OF", "an RHP",
      "an LF", "an outside hitter", "an uneven bars gymnast", "an all-around gymnast"
    ] {
      let noun = expected.split(separator: " ", maxSplits: 1)[1]
      XCTAssertEqual(AthleteNoun.withArticle(String(noun)), expected)
    }
  }

  func test_onlyWritingOrMeeting_countsAsKnowingTheCoach() {
    func hasReachedOut(_ type: InteractionType, _ direction: Direction, _ date: String = "2026-12-01") -> Bool {
      CoachContact.hasReachedOut([CoachContact(type: type, direction: direction, date: date)], today: "2026-12-31")
    }
    XCTAssertTrue(hasReachedOut(.email, .outbound))
    XCTAssertTrue(hasReachedOut(.inPersonVisit, .inbound))
    XCTAssertFalse(hasReachedOut(.email, .inbound))
    XCTAssertFalse(hasReachedOut(.email, .outbound, "2027-01-05"))
  }
}
