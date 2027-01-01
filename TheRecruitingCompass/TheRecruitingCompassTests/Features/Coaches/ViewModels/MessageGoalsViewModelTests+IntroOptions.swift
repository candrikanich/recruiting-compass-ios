import XCTest
@testable import TheRecruitingCompass

/// How an intro ends, its roster note, its subject, and the check before it's sent.
extension MessageGoalsViewModelTests {
  private func useIntroOptions() {
    let ending = "[[askInfo|Info?]][[askCall|Call?]][[callTimes| {{callTimes}}.]][[askEvent|See me at {{eventName}}]]"
      + "[[eventDates|, {{eventDates}}]][[askFit|Fit?]]"
    templates.mockAssembled["intro"]?.subject = "{{playerName}}[[standout|, {{standout}}]]"
    templates.mockAssembled["intro"]?.body = "{{programNote}} \(ending)"
    templates.mockAssembled["roster-need"] = AssembledMessage(
      subject: "{{playerName}}", body: "Need.[[rosterNeedNote| {{rosterNeedNote}}]] {{programNote}} \(ending)",
      requiredVariables: ["programNote"])
  }

  func test_introEnding_isAnInvitationWhenTheContactDateIsUnknown() async {
    useIntroOptions()
    let goals = await makeGoals(events: [
      event("Elite Camp", "2999-06-20", type: .camp), event("Summer Classic", "2999-07-01")])
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Why."
    XCTAssertTrue(goals.mayNotReplyYet)
    XCTAssertEqual(goals.closing, .event)
    XCTAssertEqual(goals.composer.cleanBody, "Why. See me at Summer Classic, Jul 1, 2999", "a camp isn't theirs to visit")
    XCTAssertFalse(goals.composer.isSendBlocked)

    goals.choose { $0.ask = .info }
    XCTAssertEqual(goals.composer.cleanBody, "Why. Info?")
    XCTAssertEqual(goals.composer.missingInfoFields.map(\.id), ["programNote"], "no event details to ask for")
  }

  func test_introEnding_withNoEvent_asksForInformation_andTakesOneTypedIn() async {
    useIntroOptions()
    let goals = await makeGoals()
    goals.begin(.intro)
    XCTAssertEqual(goals.closing, .info)
    goals.choose { $0.ask = .event }
    XCTAssertEqual(goals.choices.event, .unsaved)
    XCTAssertEqual(goals.composer.missingRequiredNames, ["Event name"])
  }

  func test_introEnding_aCallKeepsItsTimes_andNeverHoldsTheSend() async {
    useIntroOptions()
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Why."
    goals.choose { $0.ask = .call; $0.timeZone = "" }
    XCTAssertEqual(goals.composer.cleanBody, "Why. Call?")
    XCTAssertFalse(goals.composer.isSendBlocked)
    goals.choose {
      $0.calls = [
        CallWindow(date: "2999-07-01", start: "16:00", end: "17:00"),
        CallWindow(date: "2999-07-02", start: "09:00", end: "09:30")]
      $0.timeZone = "ET"
    }
    XCTAssertEqual(
      goals.composer.cleanBody, "Why. Call? Mon, Jul 1, 4:00–5:00 PM or Tue, Jul 2, 9:00–9:30 AM ET.")
  }

  func test_rosterNeed_isTheAthletesOwnWords_savedForTheSchool() async {
    useIntroOptions()
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.choose { $0.rosterNeed = true; $0.ask = .info }
    goals.composer.authoredValues["programNote"] = "Why."
    XCTAssertEqual(goals.composer.selectedTemplate?.slug, "roster-need")
    XCTAssertNil(goals.composer.authoredValues["rosterNeedNote"], "never filled in for them")
    XCTAssertEqual(goals.composer.cleanBody, "Need. Why. Info?")
    let field = goals.composer.missingInfoFields.first { $0.id == "rosterNeedNote" }
    XCTAssertEqual(
      field?.prompt,
      "Check the roster. Is anyone at your position graduating? Only mention what you've verified.")
    XCTAssertEqual(field?.editableByParent, false)

    goals.composer.authoredValues["rosterNeedNote"] = "Two seniors."
    XCTAssertEqual(goals.composer.cleanBody, "Need. Two seniors. Why. Info?")
    await goals.composer.persistOutreachNotes()
    XCTAssertEqual(schools.lastSavedOutreachChanges?["roster_need_note"], "Two seniors.")
  }

  func test_rosterNeed_isntOfferedWithoutItsWording() async {
    let goals = await makeGoals()
    XCTAssertFalse(goals.hasRosterNeed)
  }

  func test_standout_showsTheUsualOne_andAPickOrNothingReplacesIt() async {
    useIntroOptions()
    let goals = await makeGoals()
    goals.begin(.intro)
    XCTAssertEqual(goals.standouts.selected, "none")
    goals.choose { $0.referred = true }
    XCTAssertEqual(goals.standouts.options.map(\.id), ["usual", "none"])
    XCTAssertEqual(goals.standouts.selected, "usual")
    goals.composer.authoredValues["referrerName"] = "Marcus Webb"
    XCTAssertEqual(goals.composer.cleanSubject, "Pat, Referred by Marcus Webb")
    goals.choose { $0.standout = "none" }
    XCTAssertEqual(goals.composer.cleanSubject, "Pat")
  }

  func test_preSend_blocksAnotherSchoolAndPlaceholders_butOnlyWarnsForTheRest() async {
    let goals = await makeGoals()
    schools.stubbedSchools = [
      InboxFixtures.school(id: "s2", name: "Hillcrest College"),
      InboxFixtures.school(id: "s1", name: "Duke University")]
    goals.composer.configureContext(loggedBy: "u1", familyUnitId: "f1")
    await goals.composer.loadOtherSchools()
    XCTAssertEqual(goals.composer.otherSchools, ["Hillcrest College"])

    goals.beginOwn()
    goals.composer.editedBody = "Hi there."
    XCTAssertEqual(goals.composer.preSendIssues.map(\.kind), ["coachName"])
    XCTAssertFalse(goals.composer.isSendBlocked)
    goals.composer.editedBody = "Coach Smith, I'd love to play at Hillcrest College."
    XCTAssertEqual(goals.composer.preSendIssues.map(\.kind), ["wrongSchool"])
    XCTAssertTrue(goals.composer.isSendBlocked)
    goals.composer.editedBody = "Coach Smith, I play for [team]."
    XCTAssertTrue(goals.composer.isSendBlocked)
  }

  func test_preSend_saysWhenSchoolsCouldntBeChecked() async {
    let goals = await makeGoals()
    goals.composer.configureContext(loggedBy: "u1", familyUnitId: "f1")
    schools.shouldThrowError = true
    await goals.composer.loadOtherSchools()
    goals.beginOwn()
    goals.composer.editedBody = "Coach Smith, hello."
    XCTAssertEqual(goals.composer.preSendIssues.map(\.kind), ["schoolsUnchecked"])
  }

  func test_schoolNotes_saveOnlyWhatChanged_andClearAsNull() throws {
    let saved = SchoolOutreachNotes(whyProgram: "Why.", fitReason: "Fit.", rosterNeedNote: "Need.")
    let edited = SchoolOutreachNotes(whyProgram: "New.", fitReason: "Fit.")
    let data = try JSONEncoder().encode(edited.changes(from: saved))
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(Set(json.keys), ["why_program", "roster_need_note"])
    XCTAssertEqual(json["why_program"] as? String, "New.")
    XCTAssertTrue(json["roster_need_note"] is NSNull)
  }

  func test_schoolNotes_saveAfterAFailedLoad_leavesTheOthersAlone() async {
    schools.shouldThrowError = true
    let goals = await makeGoals()
    schools.shouldThrowError = false
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Your staff develops infielders."
    await goals.composer.persistOutreachNotes()
    XCTAssertEqual(schools.lastSavedOutreachChanges, ["why_program": "Your staff develops infielders."])
  }
}
