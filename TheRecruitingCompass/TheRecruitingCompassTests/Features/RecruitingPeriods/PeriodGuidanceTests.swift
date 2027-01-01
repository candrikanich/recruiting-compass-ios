import XCTest
@testable import TheRecruitingCompass

/// ios#1061: the notes beside a message and an event. Web's `periodGuidance.spec.ts`, plus each period type.
final class PeriodGuidanceTests: XCTestCase {
  private func outreach(
    _ day: String, division: Division? = .d1, sport: String? = "Baseball", gender: String? = "male"
  ) -> String? {
    PeriodGuidance.outreachNote(GuidanceInput(division: division, sport: sport, gender: gender), day: day)
  }

  private func event(
    _ type: EventType? = .unofficialVisit, start: String? = "2027-01-08", end: String? = nil,
    today: String = "2026-12-29", division: Division? = .d1, sport: String? = "Baseball", gender: String? = "male"
  ) -> String? {
    PeriodGuidance.eventNote(
      GuidanceInput(division: division, sport: sport, gender: gender), type: type, start: start, end: end,
      today: today)
  }

  private let shutdownNote = "Coaches at this school can't call, text or email you back through Dec 27, 2026. "
    + "Save your message as a draft in your email app, and send it after that."
  private let deadNote = "This school is in a dead period through Jan 10, 2027. Coaches can't talk with you in "
    + "person, but the NCAA still allows messages."
  private let disclaimer = "Rules change. Confirm with the NCAA or the school."

  // MARK: - Messages

  func test_shutdown_suggestsADraft_withTheEndDate_onItsFirstAndLastDay() {
    XCTAssertEqual(outreach("2026-12-22"), shutdownNote)
    XCTAssertEqual(outreach("2026-12-27"), shutdownNote)
    XCTAssertNil(outreach("2026-12-21"))
    XCTAssertNil(outreach("2026-12-28"))
  }

  func test_deadPeriod_saysMessagesAreStillAllowed() {
    XCTAssertEqual(outreach("2027-01-08"), deadNote + " When they can write back also depends on your grade and sport.")
    XCTAssertEqual(outreach("2027-01-07"), outreach("2027-01-10"))
    XCTAssertNil(outreach("2027-01-06"))
    XCTAssertNil(outreach("2027-01-11"))
  }

  func test_deadPeriodInDivisionTwo_hasNoGradeLimit() throws {
    let note = try XCTUnwrap(outreach("2026-11-10", division: .d2))
    XCTAssertTrue(note.contains("the NCAA still allows messages"), note)
    XCTAssertFalse(note.contains("depends on your grade"), note)
  }

  func test_womensBasketballInJuly_blocksMessagesLikeAShutdown() throws {
    let note = try XCTUnwrap(outreach("2027-07-10", sport: "Basketball", gender: "female"))
    XCTAssertTrue(note.contains("Save your message as a draft"), note)
  }

  /// Contact, evaluation and quiet periods all let coaches write back.
  func test_periodsThatAllowMessages_sayNothing() {
    XCTAssertNil(outreach("2027-03-01"), "contact")
    XCTAssertNil(outreach("2027-07-10", sport: "Football"), "evaluation and quiet")
    XCTAssertNil(outreach("2026-12-29"), "quiet")
  }

  func test_noNote_whereThereIsNoCalendarOrWeCannotTell() {
    for division in [Division.d3, .naia, .juco, nil] {
      XCTAssertNil(outreach("2026-12-25", division: division), "\(String(describing: division))")
      XCTAssertNil(event(division: division), "\(String(describing: division))")
    }
    XCTAssertNil(outreach("2026-12-25", sport: nil))
    XCTAssertNil(outreach("2026-08-12", sport: "Basketball", gender: nil))
    XCTAssertNil(outreach("2027-08-15"))
  }

  func test_football_onlyWhenFbsAndFcsAgree() throws {
    XCTAssertTrue(try XCTUnwrap(outreach("2026-12-28", sport: "Football")).contains("dead period"))
    XCTAssertNil(outreach("2026-12-10", sport: "Football"))
  }

  func test_football_givesNoEndDateWhenTheTwoEndOnDifferentDays() throws {
    let note = try XCTUnwrap(outreach("2027-08-10", sport: "Football"))
    XCTAssertTrue(note.contains("This school is in a dead period right now."), note)
    XCTAssertFalse(note.contains("2027"), note)
  }

  // MARK: - Events

  func test_visitsAndCampsInADeadPeriod_sayCoachesCannotTalk() {
    for type in [EventType.officialVisit, .unofficialVisit, .camp] {
      XCTAssertEqual(
        event(type),
        "This school has a dead period from Jan 7 to Jan 10. Coaches can't talk with you in person then, so check "
          + "the date with the school. " + disclaimer, type.rawValue)
    }
  }

  func test_showcasesAndGamesInAQuietPeriod_sayCoachesCannotComeWatch() {
    for type in [EventType.showcase, .game] {
      XCTAssertEqual(
        event(type, start: "2027-01-20"),
        "This school has a quiet period from Jan 11 to Feb 28. Coaches from this school can't come watch you "
          + "compete in person then. " + disclaimer, type.rawValue)
    }
    XCTAssertNil(event(.unofficialVisit, start: "2027-01-20"), "a campus visit in a quiet period is fine")
  }

  /// A contact period rules nothing out; an evaluation period only rules out meeting off campus, which no event needs.
  func test_contactAndEvaluationPeriods_sayNothing() {
    for type in EventType.allCases {
      XCTAssertNil(event(type, start: "2027-03-01"), "contact \(type)")
      XCTAssertNil(event(type, start: "2027-07-10", sport: "Soccer", gender: "nil"), "no period \(type)")
    }
    XCTAssertNil(event(.camp, start: "2027-04-20", sport: "Football"), "evaluation")
  }

  func test_shutdown_rulesOutVisitsAndWatching() {
    for type in [EventType.officialVisit, .unofficialVisit, .camp, .showcase, .game] {
      let note = event(type, start: "2026-12-25", today: "2026-12-01")
      XCTAssertTrue(note?.hasPrefix("This school has a recruiting shutdown from Dec 22 to Dec 27.") == true,
                    "\(type): \(note ?? "nil")")
    }
  }

  func test_tournamentAndMissingTypeOrDate_sayNothing() {
    XCTAssertNil(event(.tournament))
    XCTAssertNil(event(nil))
    XCTAssertNil(event(start: nil))
    XCTAssertNil(event(start: ""))
    XCTAssertNil(event(start: "12027-01-08"))
    XCTAssertNil(event(start: "2027-09-01"))
  }

  func test_everyDayOfALongerEventIsChecked() throws {
    XCTAssertTrue(try XCTUnwrap(event(start: "2027-01-05", end: "2027-01-07")).contains("dead period"))
    XCTAssertNil(event(start: "2027-01-05", end: "2027-01-06"))
    XCTAssertNotNil(event(start: "2027-01-08T00:00:00", end: "12027-01-08"))
  }

  func test_aConflictOnTheFifthDayOfAnEventIsFound() throws {
    let note = try XCTUnwrap(event(.camp, start: "2027-01-03", end: "2027-01-08"))
    XCTAssertTrue(note.hasPrefix("This school has a dead period from Jan 7 to Jan 10."), note)
  }

  func test_theFirstAndLastDayOfAPeriodCount_andTheDaysAroundItDoNot() {
    XCTAssertEqual(
      ["2027-01-06", "2027-01-07", "2027-01-10", "2027-01-11"].map { event(start: $0) != nil },
      [false, true, true, false])
  }

  func test_aFinishedEventSaysNothing_butOneStillRunningDoes() {
    XCTAssertNil(event(today: "2027-01-09"))
    XCTAssertNotNil(event(today: "2027-01-08"))
    XCTAssertNotNil(event(start: "2027-01-07", end: "2027-01-09", today: "2027-01-09"))
  }

  func test_football_namesNoPeriodWhenFbsAndFcsDiffer() {
    XCTAssertEqual(
      event(.showcase, start: "2027-07-10", sport: "Football"),
      "Coaches from this school can't come watch you compete in person on Jul 10. " + disclaimer)
    XCTAssertEqual(
      event(.showcase, start: "2027-08-10", sport: "Football")?.hasPrefix(
        "This school has a dead period on Aug 10. Coaches"), true)
  }

  /// Dec 10 is a dead period for FBS and a contact period for FCS, which can still come and watch.
  func test_football_saysNothingWhenOnlyOneOfTheTwoRulesItOut() {
    XCTAssertNil(event(.showcase, start: "2026-12-10", today: "2026-12-01", sport: "Football"))
    XCTAssertNil(event(.camp, start: "2026-12-10", today: "2026-12-01", sport: "Football"))
  }

  func test_aOneDayPeriod_isNamedByItsDayAlone() {
    XCTAssertEqual(
      event(.camp, start: "2026-11-21", today: "2026-11-01", sport: "Track & Field"),
      "This school has a dead period on Nov 21. Coaches can't talk with you in person then, so check the date with "
        + "the school. " + disclaimer)
  }

  func test_aSportsOwnLimit_isNotBlamedOnThePeriod() {
    XCTAssertEqual(
      event(.showcase, start: "2027-01-10", sport: "Lacrosse"),
      "Coaches from this school can't come watch you compete in person on Jan 10. " + disclaimer)
  }

  func test_mensBasketball_warnsAboutAJulyUnofficialVisit() {
    for day in ["2027-07-09", "2027-07-20"] {
      let note = event(start: day, sport: "Basketball")
      XCTAssertEqual(note?.contains("you can't take an unofficial visit in July"), true, note ?? "nil")
      XCTAssertNil(event(.officialVisit, start: day, sport: "Basketball"))
    }
  }

  /// Campus talk is barred too, so the note says that rather than leaning on an unofficial-visit limit.
  func test_womensBasketballInJuly_rulesOutTalkingOnEveryKindOfVisit() {
    for type in [EventType.officialVisit, .unofficialVisit, .camp] {
      XCTAssertEqual(
        event(type, start: "2027-07-10", sport: "Basketball", gender: "female"),
        "Coaches can't talk with you in person on Jul 10, so check the date with the school. " + disclaimer,
        type.rawValue)
    }
  }
}
