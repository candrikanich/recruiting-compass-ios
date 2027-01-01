import XCTest
@testable import TheRecruitingCompass

private struct Fixture: Decodable {
  struct Film: Decodable { let url: String; let title: String?; let healthStatus: VideoLinkHealth }
  struct Profile: Decodable {
    let name: String
    let gradYear: Int?
    let sport: String
    let positions: [String]
    let school, clubTeam: String
    let metrics: [TemplateMetricRow]
    let gpa: Double?
    let satScore, actScore: Int?
    let intendedMajor: String
    let films: [Film]
    let awards: [ProfileAward]
    let activities: [ProfileActivity]
    let contact: [String: String]

    var input: Resume.Input {
      .init(
        name: name, gradYear: gradYear, sport: sport, positions: positions, school: school, clubTeam: clubTeam,
        metrics: metrics, gpa: gpa, satScore: satScore, actScore: actScore, intendedMajor: intendedMajor,
        films: films.map { .init(url: $0.url, title: $0.title, health: $0.healthStatus) },
        awards: awards, activities: activities,
        contact: contact.reduce(into: [:]) { result, pair in
          if let key = Resume.ContactKey(rawValue: pair.key) { result[key] = pair.value }
        })
    }
  }
}

/// Runs the same cases as web's `resume.spec.ts`.
final class ResumeTests: XCTestCase {
  nonisolated deinit {}

  func test_sharedCases_matchWeb() throws {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "resume-cases", withExtension: "json"),
      "resume-cases.json missing from the test bundle")
    let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let profiles = try XCTUnwrap(root["profiles"] as? [String: [String: Any]])
    let cases = try XCTUnwrap(root["cases"] as? [[String: Any]])
    XCTAssertGreaterThan(cases.count, 9)

    for testCase in cases {
      let name = try XCTUnwrap(testCase["name"] as? String)
      let base = try XCTUnwrap(profiles[XCTUnwrap(testCase["profile"] as? String)], name)
      let change = try XCTUnwrap(testCase["change"] as? [String: Any], name)
      let chosen = try XCTUnwrap(testCase["chosen"] as? [String], name).compactMap(Resume.ContactKey.init)
      let data = try JSONSerialization.data(withJSONObject: base.merging(change) { $1 })
      let resume = Resume(try JSONDecoder().decode(Fixture.Profile.self, from: data).input, chosen: Set(chosen))

      XCTAssertEqual(
        resume.sections.map { section in
          [section.title] + section.rows.map { row in row.detail.map { "\(row.text)|\($0)" } ?? row.text }
        }, testCase["sections"] as? [[String]], name)
      if let headline = testCase["headline"] as? String { XCTAssertEqual(resume.headline, headline, name) }
      if let teams = testCase["teams"] as? String { XCTAssertEqual(resume.teams, teams, name) }
      if let unsourced = testCase["unsourcedMetrics"] as? [String] {
        XCTAssertEqual(resume.unsourcedMetrics, unsourced, name)
      }
    }
  }

  func test_longSections_areShortened_andNamed() {
    let awards = (1...10).map { ProfileAward(title: "Award \($0)", year: nil) }
    let resume = Resume(.init(awards: awards), chosen: [])
    XCTAssertEqual(resume.sections.first?.rows.count, Resume.maxRows)
    XCTAssertEqual(resume.shortened, ["Awards"])
  }

  func test_nothingSaved_isEmpty() {
    XCTAssertTrue(Resume(.init(), chosen: Set(Resume.ContactKey.allCases)).isEmpty)
  }

  func test_activityText_staysWithinWhatTheServerSaves() {
    XCTAssertEqual(ProfileActivity.limited(String(repeating: "a", count: 130)).count, 120)
    XCTAssertEqual(ProfileActivity.limited(String(repeating: "🏊", count: 61)).utf16.count, 120)
  }

  func test_activitiesThisVersionCantRead_areNotTreatedAsNone() throws {
    let json = """
      {"id":"p1","user_id":"a1","family_unit_id":"f1","hash_slug":"abc","is_published":false,
       "created_at":"","updated_at":"","activities":[{"kind":"new_kind","title":"Chess","detail":""}]}
      """
    let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(json.utf8))
    XCTAssertNil(profile.activities)
  }
}

/// The resume shares `SourcedReadings` with the public profile (ios#1052).
final class ResumeSameDayMetricTests: XCTestCase {
  func test_sameDayReadings_showTheOneTypedInLast() {
    var input = Resume.Input()
    input.metrics = [
      TemplateMetricRow(metricType: "velocity", value: 82, recordedDate: "2026-03-01", source: "Coach",
                        createdAt: "2026-03-01T09:00:00+00:00"),
      TemplateMetricRow(metricType: "velocity", value: 84, recordedDate: "2026-03-01", source: "Coach",
                        createdAt: "2026-03-01T17:00:00+00:00")
    ]
    XCTAssertEqual(Resume(input, chosen: []).sections.first?.rows.map(\.text), ["Fastball Velocity: 84.0 mph"])
  }
}
