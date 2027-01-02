import XCTest
@testable import TheRecruitingCompass

private struct AreaCoachFixture: Decodable {
  struct Message: Decodable { let subject, body: String; let required: [String] }
  struct Expected: Decodable, Equatable { let subject, body: String; let required: [String] }
  struct Situation: Decodable { let question: String; let includeVideo: Bool }
  struct Email: Decodable {
    let name: String
    let profile: [String: String]
    let situation: Situation
    let expected: Expected
  }
  struct School: Decodable { let area_coach_id, area_coach_source: String? }
  struct State: Decodable {
    let name: String
    let school: School
    let coachId: String
    let isSchoolContacted: Bool?
    let expected: String?
  }
  struct Contact: Decodable { let type: InteractionType; let direction: Direction; let date: String }
  struct Suggestion: Decodable {
    let name: String
    let contacts: [Contact]
    let areaCoach: String?
    let expected: String
  }
  struct Opening: Decodable { let body: String; let expected: Bool }

  let today: String
  let messages: [String: Message]
  let areaCoaches: [Email]
  let areaCoachStates: [State]
  let areaCoachSuggestions: [Suggestion]
  let openingLines: [Opening]
}

/// Runs the same cases as web's `areaCoach.spec.ts` and `openingLine.spec.ts`.
final class AreaCoachRulesTests: XCTestCase {
  nonisolated deinit {}

  private func fixture() throws -> AreaCoachFixture {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "message-goal-cases", withExtension: "json"))
    return try JSONDecoder().decode(AreaCoachFixture.self, from: Data(contentsOf: url))
  }

  func test_emails_readTheSameAsWeb() throws {
    let cases = try fixture()
    XCTAssertGreaterThan(cases.areaCoaches.count, 7)
    let source = try XCTUnwrap(cases.messages["area-coach"])
    for testCase in cases.areaCoaches {
      let profile = testCase.profile.merging(["coachSalutation": "Coach Delgado"]) { given, _ in given }
      let wording = AssembledMessage.areaCoachWording(
        question: try XCTUnwrap(.init(rawValue: testCase.situation.question)),
        includeVideo: testCase.situation.includeVideo, resolved: profile)
      let message = AssembledMessage(
        subject: source.subject, body: source.body, requiredVariables: source.required).settled(wording)
      let required = Set(message.requiredVariables)
      let body = TemplateResolver.applyOptionalSegments(message.body, values: profile, requiredKeys: required)
      XCTAssertEqual(
        AreaCoachFixture.Expected(
          subject: TemplateResolver.renderClean(message.subject, values: profile, requiredKeys: []),
          body: TemplateResolver.renderClean(body, values: profile, requiredKeys: required),
          required: message.requiredVariables),
        testCase.expected, testCase.name)
    }
  }

  func test_states_matchWeb() throws {
    let cases = try fixture().areaCoachStates
    XCTAssertGreaterThan(cases.count, 6)
    for testCase in cases {
      let state = AreaCoachState.of(
        areaCoachId: testCase.school.area_coach_id, source: testCase.school.area_coach_source,
        coachId: testCase.coachId, isSchoolContacted: testCase.isSchoolContacted)
      XCTAssertEqual(state?.rawValue, testCase.expected, testCase.name)
    }
  }

  func test_suggestions_matchWeb() throws {
    let cases = try fixture()
    XCTAssertGreaterThan(cases.areaCoachSuggestions.count, 5)
    for testCase in cases.areaCoachSuggestions {
      let goal = MessageGoal.suggested(
        today: cases.today,
        contacts: testCase.contacts.map { CoachContact(type: $0.type, direction: $0.direction, date: $0.date) },
        events: [], areaCoach: testCase.areaCoach.flatMap(AreaCoachState.init(rawValue:)))
      XCTAssertEqual(goal.rawValue, testCase.expected, testCase.name)
    }
  }

  func test_openingLines_matchWeb() throws {
    let cases = try fixture().openingLines
    XCTAssertGreaterThan(cases.count, 9)
    for testCase in cases {
      XCTAssertEqual(AreaCoachRules.opensWithAthlete(testCase.body), testCase.expected, testCase.body)
    }
  }

  func test_positionNamesAthlete() {
    let people = [
      ("Baseball", "Shortstop"), ("Baseball", "1B"), ("Swimming", "Diver"), ("Track & Field", "Sprinter"),
      ("Wrestling", "Wrestler"), ("", "Goalkeeper")
    ]
    let events = [
      ("Swimming", "Butterfly"), ("Track & Field", "100m"), ("Gymnastics", "Vault"), ("Tennis", "Singles"),
      ("Wrestling", "152 lbs"), ("Cross Country", "Distance")
    ]
    for (sport, position) in people {
      XCTAssertTrue(AreaCoachRules.positionNamesAthlete(sport: sport, position: position), "\(sport) \(position)")
    }
    for (sport, position) in events {
      XCTAssertFalse(AreaCoachRules.positionNamesAthlete(sport: sport, position: position), "\(sport) \(position)")
    }
  }

  func test_withoutGreeting() {
    let cases = [
      ("Coach Delgado,\n\nI saw your win.", "I saw your win."),
      ("Hi Coach Delgado, I saw your win.", "I saw your win."),
      ("Good morning Coach,\nI saw your win.", "I saw your win."),
      ("Hello Coach\n\nI saw your win.", "I saw your win."),
      ("Ms. Delgado:\n\nI saw your win.", "I saw your win."),
      ("I saw your win.", "I saw your win."),
      ("Coach Delgado built a great staff.\nWow.", "Coach Delgado built a great staff.\nWow.")
    ]
    for (body, expected) in cases {
      XCTAssertEqual(AreaCoachRules.withoutGreeting(body), expected, body)
    }
  }

  func test_hasNoteBeforeQuestion() {
    let ask = "Who on your staff recruits Akron, OH?"
    let cases: [(String, Bool)] = [
      ("Coach Delgado,\n\nI saw your win.\n\n\(ask)\n\nThank you.", true),
      ("Coach Delgado,\n\nI saw your win. \(ask)", true),
      ("Coach Delgado,\n\nI saw your win\n\n\(ask)", true),
      ("Coach Delgado,\n\n\(ask)\n\nThank you for your help.", false),
      ("Hi Coach Delgado, \(ask)", false),
      (ask, false),
      ("Coach Delgado,\n\nI saw your win.", true),
      ("Coach Delgado,\n\n", false)
    ]
    for (body, expected) in cases {
      XCTAssertEqual(AreaCoachRules.hasNoteBeforeQuestion(body), expected, body)
    }
  }
}
