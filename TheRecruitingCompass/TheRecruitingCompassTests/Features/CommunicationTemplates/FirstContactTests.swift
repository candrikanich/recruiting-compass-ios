import XCTest
@testable import TheRecruitingCompass

private struct Fixture: Decodable {
  struct Message: Decodable { let body: String; let required: [String] }
  struct Render: Decodable {
    let name, message, expected: String
    let values: [String: String]
    let without: [String]
  }
  struct Starters: Decodable {
    struct Situation: Decodable {
      let channel: FirstContact.Channel
      let canCall: Bool
      let schoolName: String
    }
    let name: String
    let situation: Situation
    let expected: [String]
  }
  struct Warning: Decodable {
    let name, body: String
    let identity: FirstContact.Identity
    let expected: [String]
  }
  struct OfferAsk: Decodable { let text: String; let expected: Bool }

  let profile: [String: String]
  let messages: [String: Message]
  let renders: [Render]
  let starters: [Starters]
  let warnings: [Warning]
  let offerAsks: [OfferAsk]
}

/// Runs the same cases as web's `firstContact.spec.ts`.
final class FirstContactTests: XCTestCase {
  nonisolated deinit {}

  private func fixture() throws -> Fixture {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "first-contact-cases", withExtension: "json"),
      "first-contact-cases.json missing from the test bundle")
    return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
  }

  func test_whatTheCoachReads_matchesWeb() throws {
    let fixture = try fixture()
    XCTAssertGreaterThan(fixture.renders.count, 20)
    for testCase in fixture.renders {
      let message = try XCTUnwrap(fixture.messages[testCase.message])
      var values = fixture.profile.merging(testCase.values) { $1 }
      for key in testCase.without { values[key] = nil }
      let context = ResolverContext(
        tables: [:], prefs: [:],
        locationPrefs: ["city": values["hometownCity"], "state": values["hometownState"]].compactMapValues { $0 },
        authored: [:], derived: [:], metrics: [], events: [], now: Date(timeIntervalSince1970: 0))
      values["hometown"] = TemplateResolver.computed["hometown"]?(context)
      let text = TemplateResolver.renderClean(message.body, values: values, requiredKeys: Set(message.required))
      XCTAssertEqual(text, testCase.expected, testCase.name)
      // Only a missing name leaves a blank, and that one holds the send.
      XCTAssertEqual(
        TemplateResolver.findUnresolved(text), testCase.without.contains("playerName") ? ["playerName"] : [],
        testCase.name)
    }
  }

  func test_closingStarters_matchWeb() throws {
    for testCase in try fixture().starters {
      let starters = FirstContact.closingStarters(
        channel: testCase.situation.channel, canCall: testCase.situation.canCall,
        schoolName: testCase.situation.schoolName)
      XCTAssertEqual(starters, testCase.expected, testCase.name)
      XCTAssertTrue(starters.allSatisfy(ClosingNudge.endsWithQuestion), testCase.name)
      XCTAssertFalse(starters.contains(where: FirstContact.asksForOffer), testCase.name)
    }
  }

  func test_warnings_matchWeb_andNeverBlock() throws {
    for testCase in try fixture().warnings {
      let issues = FirstContact.issues(body: testCase.body, identity: testCase.identity)
      XCTAssertEqual(issues.map(\.kind), testCase.expected, testCase.name)
      XCTAssertTrue(issues.allSatisfy { $0.severity == .warn }, testCase.name)
    }
  }

  func test_identityWarning_namesWhatTheOpeningLeavesOut() {
    let issues = FirstContact.issues(
      body: "I'm Sam Rivera, from Northfield.\nWhat's next?",
      identity: .init(name: "Sam Rivera", gradYear: "2028", position: "SS", city: "Northfield"))
    XCTAssertEqual(issues.map(\.message), [
      "Your first sentence doesn't say grad year or position/event. Coaches need that to know who's writing."])
  }

  func test_askingForAnOffer_matchesWeb() throws {
    for testCase in try fixture().offerAsks {
      XCTAssertEqual(FirstContact.asksForOffer(testCase.text), testCase.expected, testCase.text)
    }
  }
}
