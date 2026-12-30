import XCTest
@testable import TheRecruitingCompass

private struct Fixture: Decodable {
  struct Nudge: Decodable {
    let name, text: String
    let channel: ClosingNudge.Channel
    let contact: String
    let limit: Int?
    let expected: String?
  }
  struct Question: Decodable { let text: String; let expected: Bool }
  let nudges: [Nudge]
  let endsWithQuestion: [Question]
}

/// Runs the same cases as web's `closingNudge.spec.ts`.
final class ClosingNudgeTests: XCTestCase {
  nonisolated deinit {}

  private func fixture() throws -> Fixture {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "closing-nudge-cases", withExtension: "json"),
      "closing-nudge-cases.json missing from the test bundle")
    return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
  }

  func test_nudges_matchWeb() throws {
    let cases = try fixture().nudges
    XCTAssertGreaterThan(cases.count, 40)
    for testCase in cases {
      let contact = try XCTUnwrap(ContactWindowState(rawValue: testCase.contact))
      let nudge = ClosingNudge.find(
        in: testCase.text, channel: testCase.channel, contact: contact, limit: testCase.limit)
      XCTAssertEqual(nudge?.options.first?.text, testCase.expected, testCase.name)
      for option in nudge?.options ?? [] {
        XCTAssertNil(
          ClosingNudge.find(
            in: option.text, channel: testCase.channel, contact: contact, limit: testCase.limit),
          "\(testCase.name): gone once its question is used")
      }
    }
  }

  func test_endsWithQuestion_matchesWeb() throws {
    for testCase in try fixture().endsWithQuestion {
      XCTAssertEqual(ClosingNudge.endsWithQuestion(testCase.text), testCase.expected, testCase.text)
    }
  }

  func test_offersTwoQuestions_replacingOnlyThePassiveLine() {
    let nudge = ClosingNudge.find(
      in: "New film. Let me know if you’re interested.", channel: .email, contact: .open, limit: nil)
    XCTAssertEqual(nudge?.options.count, 2)
    XCTAssertEqual(nudge?.options.map(\.text), nudge?.options.map { "New film. \($0.question)" })
    XCTAssertEqual(
      nudge?.suggestion, "Try ending with a question. It gives the coach something specific to answer.")
  }
}
