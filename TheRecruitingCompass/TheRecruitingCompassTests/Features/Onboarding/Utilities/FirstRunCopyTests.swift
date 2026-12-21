import Testing
import Foundation
@testable import TheRecruitingCompass

@Suite("FirstRunCopy — wording and rules shared with web#1536")
struct FirstRunCopyTests {

  private func member(role: String) -> FamilyMember {
    FamilyMember(
      id: "m-\(role)", userId: "u-\(role)", familyUnitId: "fam-1", role: role,
      addedAt: nil, user: nil, canRemove: nil, removeBlockedReason: nil
    )
  }

  @Test func introIsTheApprovedSentence() {
    #expect(
      FirstRunCopy.intro
        == "The Recruiting Compass guides your family through recruiting: what to do next, with every school, "
        + "coach, and conversation in one place."
    )
  }

  @Test func promptsLeadWithTheSchoolQuestion() {
    #expect(FirstRunCopy.schoolPrompt(for: .player) == "Which school are you most excited about?")
    #expect(FirstRunCopy.schoolPrompt(for: nil) == "Which school are you most excited about?")
    #expect(FirstRunCopy.schoolPrompt(for: .parent) == "Which school is your athlete most excited about?")
  }

  @Test func dashboardHelpMatchesWebAndUnavailableMessageIsAnIosVariant() {
    // Platform variant on purpose: web says "Refresh to try again."; pull to refresh is the iOS gesture.
    #expect(FirstRunCopy.nextStepsUnavailable == "Couldn't load your next steps. Pull to refresh.")
    #expect(FirstRunCopy.helpStatusScore.hasPrefix("Your status score appears once you've added a coach"))
    #expect(FirstRunCopy.helpDashboard.contains("Next up, at the top of your dashboard"))
    #expect(!FirstRunCopy.helpDashboard.contains("TRC") && !FirstRunCopy.helpStatusScore.contains("TRC"))
  }

  @Test func skipLabelIsNotSureYet() {
    #expect(FirstRunCopy.skipLabel == "Not sure yet")
  }

  @Test func parentWithNoAthleteGetsNoSchoolStep() {
    #expect(FirstRunCopy.connectedAthlete(in: []) == nil)
    #expect(FirstRunCopy.connectedAthlete(in: [member(role: "parent")]) == nil)
  }

  @Test func parentWithAConnectedAthleteGetsTheSchoolStep() {
    #expect(FirstRunCopy.connectedAthlete(in: [member(role: "parent"), member(role: "player")])?.userId == "u-player")
  }

  @Test func helpCenterExplainsTheSchoolStepAndSkip() {
    #expect(FirstRunCopy.helpFirstSchool.contains("which school you're most excited about"))
    #expect(FirstRunCopy.helpFirstSchool.contains("Not sure yet"))
    #expect(FirstRunCopy.helpFirstSchool.contains("favorite"))
  }

  // MARK: - Parent before the athlete joins (web#1540)

  @Test func pendingCopyMatchesWeb() {
    #expect(FirstRunCopy.pendingStepsHeading(athleteFirstName: "Riley") == "Next steps for Riley")
    #expect(FirstRunCopy.pendingStepsHeading(athleteFirstName: nil) == "Next steps for your athlete")
    #expect(
      FirstRunCopy.pendingStepsNote(athleteFirstName: "Riley")
        == "Riley will see these, and the school you add, when they join. They complete the steps themselves."
    )
    #expect(
      FirstRunCopy.pendingStepsNote(athleteFirstName: nil)
        == "They will see these, and the school you add, when they join. They complete the steps themselves."
    )
    #expect(FirstRunCopy.pendingTopSchoolLabel == "Top school so far: ")
  }

  @Test func pendingCardShowsOnlyForAParentWithNoAthleteOnceTheFamilyHasLoaded() {
    #expect(FirstRunCopy.showsPendingAthleteCard(isParent: true, membership: .member, athleteCount: 0))
    #expect(!FirstRunCopy.showsPendingAthleteCard(isParent: true, membership: .member, athleteCount: 1))
    #expect(!FirstRunCopy.showsPendingAthleteCard(isParent: false, membership: .member, athleteCount: 0))
    for status in [FamilyMembershipStatus.unknown, .none, .failed] {
      #expect(!FirstRunCopy.showsPendingAthleteCard(isParent: true, membership: status, athleteCount: 0))
    }
  }

  @Test func helpExplainsTheParentBeforeAthletePath() {
    #expect(FirstRunCopy.helpParentBeforeAthlete.contains("before your athlete does"))
    #expect(FirstRunCopy.helpParentBeforeAthlete.contains("read them but not complete them"))
    #expect(FirstRunCopy.helpFirstSchool.contains("even before the athlete has joined"))
    #expect(!FirstRunCopy.helpParentBeforeAthlete.contains("TRC"))
  }
}
