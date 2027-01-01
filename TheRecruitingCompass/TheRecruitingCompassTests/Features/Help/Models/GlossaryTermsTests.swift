import Testing
@testable import TheRecruitingCompass

@Suite("Glossary")
struct GlossaryTermsTests {
  @Test func theAppsOwnWordsAreExplained() {
    #expect(GlossaryTerms.app.map(\.term) == [
      "Family Code", "Favorite", "Forwarded emails", "Interaction", "Next up", "Pace", "Plan (recruiting)", "Public profile",
      "Read-only plan", "School status", "Since you were away"
    ])
  }

  /// Web's `glossaryTerms.ts`: the period definitions come from the rules map.
  @Test func periodTermsUseTheRulesMapsDefinitions() {
    let definitions = Dictionary(uniqueKeysWithValues: GlossaryTerms.recruiting.map { ($0.term, $0.definition) })
    #expect(definitions["Contact Period"]
      == "Coaches can talk with you in person on or off their campus, watch you compete, and call or message you.")
    #expect(definitions["Dead Period"]
      == "Coaches can't talk with you in person anywhere, even on campus, but they can still call and message you.")
    #expect(definitions["Evaluation Period"] == RecruitingRules.rule(for: .evaluation).definition)
    #expect(definitions["Quiet Period"] == RecruitingRules.rule(for: .quiet).definition)
    #expect(definitions["Recruiting Shutdown"]
      == "All recruiting stops: no calls, no messages, no visits, and no talking in person.")
    #expect(definitions["Recruiting Calendar"] == "The NCAA's sport-specific schedule of contact, evaluation, quiet, "
      + "and dead periods and recruiting shutdowns that governs when a coach can contact a recruit.")
  }

  @Test func idsAreUniqueAcrossBothGroups() {
    let ids = (GlossaryTerms.app + GlossaryTerms.recruiting).map(\.id)
    #expect(Set(ids).count == ids.count)
  }

  /// The status entry lists every status by the name its badge shows.
  @Test func schoolStatusNamesMatchTheApp() throws {
    let entry = try #require(GlossaryTerms.app.first { $0.id == "app-school-status" })
    for option in SchoolStatus.selectable {
      #expect(entry.definition.contains(option.displayName))
    }
  }

  @Test func theLastPlanStageIsNotASchoolStatus() {
    #expect(TimelinePhase.committed.displayLabel == "After committing")
    #expect(TimelinePhase.committed.gradeLabel == "After committing")
    #expect(TimelinePhase.committed.yearLabel == nil)
    #expect(TimelinePhase.junior.yearLabel == "Junior")
    #expect(SchoolStatus.committed.displayName == "Committed")
  }
}
