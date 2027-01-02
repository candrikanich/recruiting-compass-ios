import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// What keeps a typed film link, hometown and choice from being lost, overwritten or written unasked.
extension AreaCoachMessageTests {
  func test_filmLink_takesAWorkingOne_andKeepsWhatTheAthletePutThere() async {
    films.links = [
      AreaFilmStub.link("https://hudl.example/v/dead", health: .broken), AreaFilmStub.link("https://hudl.example/v/2")
    ]
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    goals.choose { $0.includeVideo = true }
    XCTAssertEqual(goals.composer.authoredValues["filmLink"], "https://hudl.example/v/2")
    goals.composer.authoredValues["filmLink"] = ""
    goals.choose { $0.question = .staff }
    XCTAssertEqual(goals.composer.authoredValues["filmLink"], "", "a link taken out stays out")

    goals.begin(.areaCoach)
    goals.composer.authoredValues["filmLink"] = "https://hudl.example/v/mine"
    goals.choose { $0.includeVideo = true }
    XCTAssertEqual(goals.composer.authoredValues["filmLink"], "https://hudl.example/v/mine")

    films.links = [AreaFilmStub.link("https://hudl.example/v/dead", health: .broken)]
    let onlyBroken = await makeGoals()
    onlyBroken.begin(.areaCoach)
    onlyBroken.choose { $0.includeVideo = true }
    XCTAssertEqual(onlyBroken.composer.authoredValues["filmLink"], "https://hudl.example/v/dead")
  }

  func test_otherMessages_canBeABareQuestion() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.editedBody = "Can we talk this week?"
    XCTAssertFalse(goals.composer.preSendIssues.contains { $0.kind == "noteBeforeQuestion" })
  }

  func test_theFormsChoices_changeTheQuestionAndTheFilm() async throws {
    AccessibilityAutomation.require()
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow()
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 2000)
    window.rootViewController = UIHostingController(rootView: MessageGoalForm(goals: goals))
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    for label in ["Who to contact at a school with a small staff", "Add a link to my film"] {
      var match: NSObject?
      for _ in 0..<600 where match == nil {
        window.layoutIfNeeded()
        match = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == label }
        if match == nil { try await Task.sleep(for: .milliseconds(50)) }
      }
      XCTAssertEqual(match?.accessibilityActivate(), true, label)
    }
    XCTAssertEqual(goals.choices.question, .staff)
    XCTAssertTrue(goals.choices.includeVideo)
  }

  func test_handOff_recordsWhichQuestionWasAsked() async {
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    goals.handedOff()
    goals.choose { $0.question = .staff }
    goals.choose { $0.includeVideo = true }
    goals.handedOff()
    XCTAssertEqual(
      harness.transport.events(named: "message_opened").map { $0.properties["add_ons"] as? [String] },
      [["area"], ["staff", "film"]])
  }

  func test_tickedHometown_keepsTheHalfThatWasAlreadySaved() async {
    preferences.stubbedHomeLocation = HomeLocation(city: "Toledo")
    let cityKnown = await makeGoals()
    cityKnown.begin(.areaCoach)
    cityKnown.composer.authoredValues["hometownState"] = "OH"
    cityKnown.composer.savesHometown = true
    await cityKnown.composer.commitMissingInfo()
    XCTAssertEqual(preferences.savedHomeLocation, HomeLocation(city: "Toledo", state: "OH"))

    preferences.stubbedHomeLocation = HomeLocation(state: "OH")
    let stateKnown = await makeGoals()
    stateKnown.begin(.areaCoach)
    stateKnown.composer.authoredValues["hometownCity"] = "Akron"
    stateKnown.composer.savesHometown = true
    await stateKnown.composer.commitMissingInfo()
    XCTAssertEqual(preferences.savedHomeLocation, HomeLocation(city: "Akron", state: "OH"))
  }

  func test_tickedHometown_isNotWritten_whenBlankOrNoLongerAskedFor() async {
    let blank = await makeGoals()
    blank.begin(.areaCoach)
    blank.composer.savesHometown = true
    await blank.composer.commitMissingInfo()
    XCTAssertEqual(preferences.saveCallCount, 0, "nothing typed")

    let switched = await makeGoals()
    beginAreaCoach(switched)
    switched.composer.savesHometown = true
    switched.choose { $0.question = .staff }
    await switched.composer.commitMissingInfo()
    XCTAssertEqual(preferences.saveCallCount, 0, "the message no longer asks for it")
  }

  func test_aNewMessage_startsUnticked_withoutTheOldNotice() async {
    preferences.saveErrorsByCategory[.location] = URLError(.notConnectedToInternet)
    let goals = await makeGoals()
    beginAreaCoach(goals)
    goals.composer.savesHometown = true
    await goals.composer.commitMissingInfo()
    XCTAssertNotNil(goals.composer.hometownNotice)
    goals.begin(.intro)
    XCTAssertNil(goals.composer.hometownNotice)

    beginAreaCoach(goals)
    goals.composer.savesHometown = true
    goals.begin(.areaCoach)
    XCTAssertFalse(goals.composer.savesHometown)
  }

  func test_replyNote_usesTheRuleForTheAthletesGender() async throws {
    let now = try XCTUnwrap(DateFormatting.parseDateOnly("2026-12-31"))
    var rule = ContactWindowRule(
      sport: "baseball", division: "D1", ruleKind: "date_before_grade", reference: "junior", windowDate: "Aug 1",
      notes: nil)
    rule.gender = "male"
    rule.sourceUrl = "https://rules.example/d1"
    rule.lastVerifiedOn = "2026-12-01"
    let goals = await makeGoals(rules: [rule], now: now, gender: "male")
    XCTAssertTrue(goals.replyNote.contains("until Aug 1, 2027"), goals.replyNote)
  }
}
