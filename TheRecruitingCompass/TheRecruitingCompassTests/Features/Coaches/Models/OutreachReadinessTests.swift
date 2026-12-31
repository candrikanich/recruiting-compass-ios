import XCTest
@testable import TheRecruitingCompass

private struct Fixture: Decodable {
  struct Metric: Decodable { let source: String?; let recordedDate: String? }
  struct Film: Decodable { let healthStatus: VideoLinkHealth }
  struct Profile: Decodable {
    let name: String
    let canEditName: Bool
    let gradYear: Int?
    let sport, position: String
    let positionApplies: Bool
    let metrics: [Metric]
    let films: [Film]?
    let gpa, satScore, actScore: Double?
    let programNote: String
    let notApplicable: [String]

    var input: OutreachReadiness.Input {
      .init(
        name: name, canEditName: canEditName, gradYear: gradYear, sport: sport, position: position,
        positionApplies: positionApplies,
        metrics: metrics.map { .init(source: $0.source, recordedDate: $0.recordedDate) },
        films: films?.map(\.healthStatus), hasAcademics: [gpa, satScore, actScore].contains { $0 != nil },
        programNote: programNote, notApplicable: notApplicable)
    }
  }
}

/// Runs the same cases as web's `readiness.spec.ts`.
final class OutreachReadinessTests: XCTestCase {
  nonisolated deinit {}

  func test_sharedCases_matchWeb() throws {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "outreach-readiness-cases", withExtension: "json"),
      "outreach-readiness-cases.json missing from the test bundle")
    let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let profiles = try XCTUnwrap(root["profiles"] as? [String: [String: Any]])
    let cases = try XCTUnwrap(root["cases"] as? [[String: Any]])
    XCTAssertGreaterThan(cases.count, 12)

    for testCase in cases {
      let name = try XCTUnwrap(testCase["name"] as? String)
      let base = try XCTUnwrap(profiles[XCTUnwrap(testCase["profile"] as? String)], name)
      let change = try XCTUnwrap(testCase["change"] as? [String: Any], name)
      let data = try JSONSerialization.data(withJSONObject: base.merging(change) { $1 })
      let items = OutreachReadiness.items(try JSONDecoder().decode(Fixture.Profile.self, from: data).input)

      XCTAssertEqual(
        items.map { "\($0.key.rawValue):\($0.state.rawValue)" }, testCase["states"] as? [String], name)
      for (key, detail) in testCase["detail"] as? [String: String] ?? [:] {
        XCTAssertEqual(items.first { $0.key.rawValue == key }?.detail, detail, name)
      }
      for (key, route) in testCase["to"] as? [String: Any] ?? [:] {
        XCTAssertEqual(items.first { $0.key.rawValue == key }?.fix.map(webRoute), route as? String, name)
      }
    }
  }

  func test_onlyTheReason_isWrittenOnTheFormItself() {
    let items = OutreachReadiness.items(.init(films: []))
    XCTAssertEqual(items.filter { $0.fix == nil }.map(\.key), [.programNote])
    XCTAssertEqual(items.first { $0.key == .metric }?.fix, .metrics)
    XCTAssertEqual(items.first { $0.key == .video }?.fix, .profile(.athletics))
    XCTAssertEqual(items.first { $0.key == .academics }?.fix, .profile(.academics))
  }

  /// Web edits every player detail on one page; iOS opens the tab that has it.
  private func webRoute(_ fix: ReadinessItem.Fix) -> String {
    switch fix {
    case .profile(.name): return "/settings/profile"
    case .profile: return "/settings/player-details"
    case .metrics: return "/performance"
    }
  }
}
