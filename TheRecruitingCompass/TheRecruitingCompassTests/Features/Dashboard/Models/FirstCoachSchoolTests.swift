import Foundation
import Testing
@testable import TheRecruitingCompass

private final class BundleToken {}

private struct CoachStepFixture: Decodable {
  struct Case: Decodable {
    struct Expected: Decodable {
      let title: String
      let to: String
    }
    let name: String
    let schools: [FirstCoachSchool.Candidate]
    let expected: Expected
  }
  let coachStep: [Case]

  static func cases(in file: String) throws -> [Case] {
    let url = try #require(Bundle(for: BundleToken.self).url(forResource: file, withExtension: "json"))
    let cases = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url)).coachStep
    #expect(cases.count > 4)
    return cases
  }
}

@Suite("The first-coach step names a school (#1021)")
struct FirstCoachSchoolTests {
  /// Web's address for the same form.
  private func webPath(_ destination: NextUpDestination) -> String? {
    guard case .addCoach(let schoolId) = destination else { return nil }
    return schoolId.map { "/coaches/new?schoolId=\($0)" } ?? "/coaches/new"
  }

  @Test func nextUpMatchesWeb() throws {
    for testCase in try CoachStepFixture.cases(in: "next-up-cases") {
      let step = try #require(
        NextUpSetupStep.all(
          isParent: false, athleteName: "Sam", coachSchool: FirstCoachSchool.pick(from: testCase.schools)
        ).first { $0.key == .firstCoach })
      #expect(step.label == testCase.expected.title, "\(testCase.name)")
      #expect(webPath(NextUpItem(step).destination) == testCase.expected.to, "\(testCase.name)")
    }
  }

  @Test func parentDayOneMatchesWeb() throws {
    for testCase in try CoachStepFixture.cases(in: "parent-day-one-cases") {
      let school = FirstCoachSchool.pick(from: testCase.schools)
      let item = ParentDayOne.item(.coach, athleteFirstName: "Sam", coachSchool: school)
      #expect(item.title == testCase.expected.title, "\(testCase.name)")
      #expect(webPath(.addCoach(schoolId: school?.id)) == testCase.expected.to, "\(testCase.name)")
    }
  }

  @Test func aParentReadsTheSameTitle_andKeepsTheAthletesNameWithoutASchool() {
    func label(_ school: FirstCoachSchool?) -> String? {
      NextUpSetupStep.all(isParent: true, athleteName: "Sam", coachSchool: school).first { $0.key == .firstCoach }?.label
    }
    #expect(label(FirstCoachSchool(id: "osu", name: "Ohio State")) == "Add a coach from Ohio State")
    #expect(label(nil) == "Help Sam track a coach")
  }

  @Test func theStepGoesAwayOnceThereIsACoach() {
    func ids(coaches: Int) -> [String] {
      NextUpContent(.init(
        schoolCount: 1, coachCount: coaches, coachSchool: FirstCoachSchool(id: "osu", name: "Ohio State")
      )).items.map(\.id)
    }
    #expect(ids(coaches: 0).contains("setup:first_coach"))
    #expect(!ids(coaches: 1).contains("setup:first_coach"))
  }
}

@Suite("Home's coach form opens with the named school")
struct HomeFormSheetTests {
  private let osu = FirstCoachSchool(id: "osu", name: "Ohio State")

  @Test func fromNextUp() {
    #expect(HomeFormSheet(.addCoach(schoolId: "osu")) == .coach(schoolId: "osu"))
    #expect(HomeFormSheet(.addCoach(schoolId: nil)) == .coach(schoolId: nil))
    #expect(HomeFormSheet(.coaches) == nil)
  }

  @Test func fromTheParentCard() {
    #expect(HomeFormSheet(.coach, coachSchool: osu) == .coach(schoolId: "osu"))
    #expect(HomeFormSheet(.coach, coachSchool: nil) == .coach(schoolId: nil))
    #expect(HomeFormSheet(.event, coachSchool: osu) == .event)
    #expect(HomeFormSheet(.invite, coachSchool: osu) == nil)
  }
}
