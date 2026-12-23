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
