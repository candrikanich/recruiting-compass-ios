import Foundation
import Testing
@testable import TheRecruitingCompass

private final class BundleToken {}

private struct DayOneFixture: Decodable {
  struct Case: Decodable {
    let name: String
    let schools: Int
    let coaches: Int
    let events: Int
    let invited: Bool
    let expected: [String]
  }
  let cases: [Case]
}

@Suite("ParentDayOne: what a parent can do before the athlete joins (#892)")
struct ParentDayOneTests {
  /// The same cases as web's `parentDayOne.spec.ts`.
  @Test func sharedCasesMatchWeb() throws {
    let url = try #require(
      Bundle(for: BundleToken.self).url(forResource: "parent-day-one-cases", withExtension: "json"))
    let cases = try JSONDecoder().decode(DayOneFixture.self, from: Data(contentsOf: url)).cases
    #expect(cases.count > 5)
    for testCase in cases {
      let steps = ParentDayOne.steps(
        schools: testCase.schools, coaches: testCase.coaches, events: testCase.events, invited: testCase.invited)
      #expect(steps.map(\.rawValue) == testCase.expected, "\(testCase.name)")
    }
  }

  @Test func copyNamesTheAthleteOrSaysYourAthlete() {
    #expect(ParentDayOne.title(athleteFirstName: "Sam") == "Next up for Sam")
    #expect(ParentDayOne.title(athleteFirstName: nil) == "Next up for your athlete")
    #expect(ParentDayOne.note(athleteFirstName: nil) == "Start now. Your athlete will see it all when they join.")
    #expect(ParentDayOne.item(.invite, athleteFirstName: "Sam").title == "Invite Sam")
    #expect(ParentDayOne.item(.invite, athleteFirstName: nil).title == "Invite your athlete")
  }

  // MARK: - What the card shows

  private func phase(
    schools: Int? = 1, statsFailed: Bool = false, isAthleteLoaded: Bool = true, isInviteSettled: Bool = false
  ) -> ParentDayOneCard.Phase {
    .resolve(
      stats: schools.map {
        DashboardStats(
          coachCount: 0, schoolCount: $0, interactionCount: 0, upcomingEventCount: 2, totalOffers: 0,
          acceptedOffers: 0, acceptanceRate: nil)
      },
      statsFailed: statsFailed, isAthleteLoaded: isAthleteLoaded, isInviteSettled: isInviteSettled)
  }

  @Test func waitsForBothReadsBeforeSuggestingAnything() {
    #expect(phase(schools: nil) == .loading)
    #expect(phase(isAthleteLoaded: false) == .loading)
  }

  @Test func failedCountsSaySoInsteadOfAskingForAFirstSchool() {
    #expect(phase(schools: nil, statsFailed: true) == .failed)
    #expect(phase(statsFailed: true) == .failed)
  }

  @Test func countsAndTheInviteDecideTheSteps() {
    #expect(phase(schools: 0) == .ready([.school, .invite]))
    #expect(phase() == .ready([.invite, .coach]))
    #expect(phase(isInviteSettled: true) == .ready([.coach]))
  }
}
