import XCTest
@testable import TheRecruitingCompass

@MainActor
final class YearPlanIntroTests: XCTestCase {
  nonisolated deinit {}

  private func lines(_ phase: TimelinePhase?, pace: Bool = false, parent: Bool = false, athlete: String? = nil) -> [String] {
    YearPlanIntro.lines(phase: phase, showsPace: pace, isParent: parent, athleteName: athlete)
  }

  func testPlayer_seesTheirYear() {
    XCTAssertEqual(lines(.junior), [
      "Each school year has its own steps. Yours is junior year.",
      "Next up shows what to do now."
    ])
  }

  func testParent_seesTheAthletesName() {
    XCTAssertEqual(lines(.junior, parent: true, athlete: "Sam").first, "Each school year has its own steps. Sam is in junior year.")
  }

  func testParentWithNoAthleteSelected_isNeverToldTheYearIsTheirs() {
    XCTAssertEqual(
      lines(.junior, parent: true).first, "Each school year has its own steps. Your athlete is in junior year.")
  }

  func testNoGraduationYear_asksForItAndNamesNoYear() {
    XCTAssertEqual(
      lines(nil).first, "Each school year has its own steps. Add a graduation year to see the right ones.")
  }

  func testCommitted_namesNoYear() {
    XCTAssertEqual(lines(.committed).first, "Each school year has its own steps.")
  }

  func testPace_isExplainedOnlyWhenShown() {
    let sentence = "Pace comes from finished tasks and coach conversations."
    XCTAssertFalse(lines(.junior).contains(sentence))
    XCTAssertEqual(lines(.junior, pace: true).last, sentence)
  }

  func testStaysClosed_whenTheSavedAnswerCouldNotBeRead() async {
    let service = MockNuxProgressService()
    service.shouldThrowOnFetch = true
    let manager = NuxProgressManager(service: service)
    await manager.load(userId: "user-1")
    XCTAssertTrue(manager.isLoaded)
    XCTAssertFalse(manager.showsYearPlanIntro, "they may already have closed it")

    service.shouldThrowOnFetch = false
    await manager.load(userId: "user-1")
    XCTAssertTrue(manager.showsYearPlanIntro)
  }

  func testShowsOnce_andOnlyAfterTheSavedAnswerLoads() {
    let manager = NuxProgressManager(service: MockNuxProgressService())
    XCTAssertFalse(manager.showsYearPlanIntro, "not loaded yet: it may already have been closed")
    manager.isLoaded = true
    XCTAssertTrue(manager.showsYearPlanIntro)
    manager.dismissPrompt(YearPlanIntro.promptKey)
    XCTAssertFalse(manager.showsYearPlanIntro)
  }

  func testPromptKey_isTheOneWebSaves() {
    XCTAssertEqual(YearPlanIntro.promptKey, "year_plan")
  }
}
