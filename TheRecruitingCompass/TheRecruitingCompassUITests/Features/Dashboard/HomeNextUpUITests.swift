import XCTest

/// What Home's "Next up", "Since you were away" and pace row put on screen (ios#889, ios#890, ios#891). Runs on the
/// Debug-only `--home-widgets-gallery` screen, which renders the real cards from fixed data without signing in.
final class HomeNextUpUITests: XCTestCase {
  private func launch(_ scenario: String, showing text: String) -> XCUIApplication {
    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchArguments += ["--home-widgets-gallery", scenario]
    app.launch()
    XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 15), "\(scenario) never showed \(text)")
    return app
  }

  private let caughtUp = "You're all caught up. New steps show up here as things change."

  @MainActor
  func test_aFailedSource_saysSomeItemsCouldNotLoad_andKeepsTheOthers() {
    let app = launch("next-up-parent-failed", showing: "Next up")

    XCTAssertTrue(app.staticTexts["Some items couldn't load."].exists)
    XCTAssertTrue(app.buttons["Try again"].exists)
    XCTAssertTrue(app.staticTexts["Take official SAT or ACT"].exists, "the other sources' items stay")
    XCTAssertFalse(app.staticTexts[caughtUp].exists)
  }

  @MainActor
  func test_unreadableSetupProgress_offersNoSetupStep_andSaysSo() {
    let app = launch("next-up-setup-failed", showing: "Next up")

    XCTAssertTrue(app.staticTexts["Couldn't load your next steps."].exists)
    XCTAssertTrue(app.buttons["Try again"].exists)
    XCTAssertFalse(app.staticTexts["next-up-setup"].exists, "nothing is known about what's done")
    XCTAssertFalse(app.staticTexts["Add your first school"].exists)
    XCTAssertFalse(app.staticTexts[caughtUp].exists)
  }

  @MainActor
  func test_unreadableCounts_neverAskForAFirstSchoolOrCoach() {
    let app = launch("next-up-counts-failed", showing: "Next up")

    XCTAssertTrue(app.staticTexts["Some items couldn't load."].exists)
    XCTAssertFalse(app.staticTexts["Add your first school"].exists)
    XCTAssertFalse(app.staticTexts["Add your first coach"].exists)
  }

  @MainActor
  func test_paceRow_showsTheLabelAndItsOneAction() {
    let app = launch("next-up-established", showing: "Next up")

    XCTAssertEqual(app.descendants(matching: .any)["pace-label"].label, "Pace: A few things to catch up on")
    XCTAssertEqual(app.buttons["pace-action"].label, "Finish a task for this year")
  }

  @MainActor
  func test_planIntro_namesTheAthletesYear() {
    let app = launch("plan-intro", showing: "Next up")

    XCTAssertTrue(app.staticTexts["Each school year has its own steps. Yours is junior year."].exists)
  }

  @MainActor
  func test_awaySummary_isALabelledRegionThatListsWhatHappened() {
    let app = launch("away", showing: "Since you were away")

    XCTAssertEqual(app.otherElements["away-summary"].label, "Since you were away")
    XCTAssertEqual(app.buttons["away-coachEmails"].label, "2 new forwarded emails to review")
    XCTAssertEqual(app.buttons["away-familyInteractions"].label, "3 interactions logged by your family")
    XCTAssertEqual(app.buttons["away-events"].label, "1 event")
    XCTAssertTrue(app.buttons["Dismiss summary"].exists)
  }

  @MainActor
  func test_awaySummary_withOnlyUpcomingDates_isLabelledByThatTitle() {
    let app = launch("away-coming-up", showing: "Coming up in the next 14 days")

    XCTAssertEqual(app.otherElements["away-summary"].label, "Coming up in the next 14 days")
    XCTAssertFalse(app.staticTexts["Since you were away"].exists)
  }

  @MainActor
  func test_help_explainsPaceAgainstTheSchoolYear() {
    let app = launch("help-phases", showing: "What your pace means")

    let meaning = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Pace comes from three things'"))
    XCTAssertTrue(meaning.firstMatch.label.contains("so no task is behind on July 1."))
    XCTAssertFalse(meaning.firstMatch.label.contains("the tasks you've finished this year"))
  }
}
