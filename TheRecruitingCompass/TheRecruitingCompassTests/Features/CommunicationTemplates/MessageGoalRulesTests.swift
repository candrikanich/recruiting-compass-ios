import XCTest
@testable import TheRecruitingCompass

private struct Fixture: Decodable {
  struct Message: Decodable, Equatable { let subject, body: String; let required: [String] }
  struct Choice: Decodable, Equatable { let email: String; let text: String? }
  struct Templates: Decodable {
    let thanks, reply: [String: Choice]
    let injury: Choice
    let firstText, updateText: String
  }
  struct Contact: Decodable { let type: InteractionType; let direction: Direction; let date: String }
  struct Upcoming: Decodable { let type: EventType; let startDate: String }
  struct Suggestion: Decodable { let name: String; let contacts: [Contact]; let events: [Upcoming]; let expected: String }
  struct Event: Decodable {
    let type: EventType
    let school_id: String?
    let registered: Bool
    let start_date: String
    let end_date: String?
  }
  struct Invite: Decodable { let name: String; let event: Event?; let schoolId: String?; let expected: Choice? }
  struct Opening: Decodable { let name: String; let contacts: [Contact]; let expected: String? }
  struct IntroSituation: Decodable { let grade: Int?; let division: String?; let beforeContactDate, referred: Bool }
  struct UpdateSituation: Decodable { let items: [String]; let opening: String?; let beforeContactDate: Bool }
  struct Case<Situation: Decodable>: Decodable {
    let name: String
    let situation: Situation
    let without, blank: [String]
    let expected: Message
  }

  struct CoachTextReplies: Decodable {
    struct Wording: Decodable { let body: String; let required: [String] }
    struct CallTime: Decodable { let name, day, time, zone, expected: String }
    struct Reply: Decodable {
      let name, scenario: String
      let answers: [String: String]
      let without: [String]
      let expected: String
    }
    let templates: [String: String]
    let wording: [String: Wording]
    let callTimes: [CallTime]
    let cases: [Reply]
  }

  let today: String
  let messages: [String: Message]
  let profile, answers: [String: String]
  let templates: Templates
  let suggestions: [Suggestion]
  let invites: [Invite]
  let openings: [Opening]
  let intros: [Case<IntroSituation>]
  let updates: [Case<UpdateSituation>]
  let coachTextReplies: CoachTextReplies
}

/// Runs the same cases as web's `goals.spec.ts` and `assembledMessages.spec.ts`, so both platforms
/// write an athlete the same message.
final class MessageGoalRulesTests: XCTestCase {
  nonisolated deinit {}

  private func fixture() throws -> Fixture {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "message-goal-cases", withExtension: "json"),
      "message-goal-cases.json missing from the test bundle")
    return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
  }

  private func contacts(_ contacts: [Fixture.Contact]) -> [CoachContact] {
    contacts.map { CoachContact(type: $0.type, direction: $0.direction, date: $0.date) }
  }

  private func choice(_ choice: TemplateChoice) -> Fixture.Choice {
    Fixture.Choice(email: choice.email, text: choice.text)
  }

  func test_suggestions_matchWeb() throws {
    let cases = try fixture()
    XCTAssertGreaterThan(cases.suggestions.count, 20)
    for testCase in cases.suggestions {
      let goal = MessageGoal.suggested(
        today: cases.today, contacts: contacts(testCase.contacts),
        events: testCase.events.map { .init(type: $0.type, startDate: $0.startDate) })
      XCTAssertEqual(goal.rawValue, testCase.expected, testCase.name)
    }
  }

  func test_invites_matchWeb() throws {
    let cases = try fixture()
    XCTAssertGreaterThan(cases.invites.count, 10)
    for testCase in cases.invites {
      let event = testCase.event.map {
        InvitedEvent(
          type: $0.type, schoolId: $0.school_id, registered: $0.registered,
          startDate: $0.start_date, endDate: $0.end_date)
      }
      let templates = InvitedEvent.templates(for: event, schoolId: testCase.schoolId, today: cases.today)
      XCTAssertEqual(templates.map(choice), testCase.expected, testCase.name)
    }
  }

  func test_templates_matchWeb() throws {
    let expected = try fixture().templates
    XCTAssertEqual(
      Dictionary(uniqueKeysWithValues: ThanksFor.allCases.map { ($0.rawValue, choice($0.templates)) }), expected.thanks)
    XCTAssertEqual(
      Dictionary(uniqueKeysWithValues: ReplyKind.allCases.map { ($0.rawValue, choice($0.templates)) }), expected.reply)
    XCTAssertEqual(choice(.injury), expected.injury)
    XCTAssertEqual(TemplateChoice.updateText(isFirstText: true), expected.firstText)
    XCTAssertEqual(TemplateChoice.updateText(isFirstText: false), expected.updateText)
  }

  func test_openings_matchWeb() throws {
    let cases = try fixture()
    XCTAssertGreaterThan(cases.openings.count, 5)
    for testCase in cases.openings {
      let opening = AssembledMessage.updateOpening(contacts: contacts(testCase.contacts), today: cases.today)
      XCTAssertEqual(opening?.rawValue, testCase.expected, testCase.name)
    }
  }

  func test_intros_readTheSameAsWeb() throws {
    let cases = try fixture()
    XCTAssertGreaterThan(cases.intros.count, 10)
    for testCase in cases.intros {
      let resolved = resolved(cases, missing: testCase.without + testCase.blank)
      let situation = testCase.situation
      let wording = AssembledMessage.introWording(
        .init(
          grade: situation.grade, division: situation.division,
          beforeContactDate: situation.beforeContactDate, referred: situation.referred),
        resolved: resolved)
      XCTAssertEqual(try render("intro", wording, resolved, cases), testCase.expected, testCase.name)
    }
  }

  func test_updates_readTheSameAsWeb() throws {
    let cases = try fixture()
    XCTAssertGreaterThan(cases.updates.count, 10)
    for testCase in cases.updates {
      let resolved = resolved(cases, missing: testCase.without + testCase.blank)
      let situation = testCase.situation
      let items = try situation.items.map { try XCTUnwrap(AssembledMessage.UpdateItem(rawValue: $0)) }
      let opening = try situation.opening.map { try XCTUnwrap(AssembledMessage.UpdateOpening(rawValue: $0)) }
      let wording = AssembledMessage.updateWording(
        .init(items: Set(items), opening: opening, beforeContactDate: situation.beforeContactDate),
        resolved: resolved)
      XCTAssertEqual(try render("update", wording, resolved, cases), testCase.expected, testCase.name)
    }
  }

  func test_coachTextReplies_matchWeb() throws {
    let cases = try fixture()
    let replies = cases.coachTextReplies
    XCTAssertEqual(
      Dictionary(uniqueKeysWithValues: CoachTextReply.allCases.map { ($0.rawValue, $0.slug) }), replies.templates)
    XCTAssertGreaterThan(replies.callTimes.count, 4)
    for testCase in replies.callTimes {
      XCTAssertEqual(
        CoachTextReply.callTime(day: testCase.day, time: testCase.time, zone: testCase.zone),
        testCase.expected, testCase.name)
    }
    XCTAssertGreaterThan(replies.cases.count, 10)
    for testCase in replies.cases {
      let reply = try XCTUnwrap(CoachTextReply(rawValue: testCase.scenario))
      let wording = try XCTUnwrap(replies.wording[reply.slug])
      let values = cases.profile.merging(testCase.answers) { $1 }.filter { !testCase.without.contains($0.key) }
      let required = Set(wording.required)
      let body = TemplateResolver.applyOptionalSegments(wording.body, values: values, requiredKeys: required)
      XCTAssertEqual(
        TemplateResolver.renderClean(body, values: values, requiredKeys: required), testCase.expected, testCase.name)
    }
  }

  func test_settled_leavesTheRestForTheResolver() {
    let message = AssembledMessage(
      subject: "{{playerName}}[[updateTopic| · {{updateTopic}}]]",
      body: "[[newFilm|Film: {{filmLink}}]][[newResults|{{updateHook}}]][[gradYear| {{gradYear}}]]",
      requiredVariables: ["playerName"])
    let settled = message.settled(.init(values: [.updateTopic: "New film", .newFilm: "yes"], required: ["filmLink"]))
    XCTAssertEqual(settled.subject, "{{playerName}} · New film")
    XCTAssertEqual(settled.body, "Film: {{filmLink}}[[gradYear| {{gradYear}}]]")
    XCTAssertEqual(settled.requiredVariables, ["playerName", "filmLink"])
  }

  func test_daysBetween_ignoresClockChangesAndBadDates() {
    XCTAssertEqual(MessageGoal.daysBetween("2027-03-13", "2027-03-15"), 2)
    XCTAssertEqual(MessageGoal.daysBetween("2027-01-02", "2026-12-28"), -5)
    XCTAssertEqual(MessageGoal.daysBetween("2026-12-28T23:30:00", "2026-12-29"), 1)
    XCTAssertNil(MessageGoal.daysBetween("", "2026-12-28"))
  }

  private func resolved(_ cases: Fixture, missing: [String]) -> [String: String] {
    cases.profile.merging(cases.answers) { $1 }.filter { !missing.contains($0.key) }
  }

  private func render(
    _ slug: String, _ wording: AssembledMessage.Wording, _ values: [String: String], _ cases: Fixture
  ) throws -> Fixture.Message {
    let source = try XCTUnwrap(cases.messages[slug])
    let message = AssembledMessage(
      subject: source.subject, body: source.body, requiredVariables: source.required).settled(wording)
    let required = Set(message.requiredVariables)
    // As the composer does it: a required blank keeps its phrase in the body, so it can hold the
    // send. The subject drops the phrase instead.
    let body = TemplateResolver.applyOptionalSegments(message.body, values: values, requiredKeys: required)
    return Fixture.Message(
      subject: TemplateResolver.renderClean(message.subject, values: values, requiredKeys: required),
      body: TemplateResolver.renderClean(body, values: values, requiredKeys: required),
      required: message.requiredVariables)
  }
}
