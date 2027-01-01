import XCTest
@testable import TheRecruitingCompass

/// ios#1060: the words on a school's "What coaches can do right now" card, matching web's card.
final class RecruitingPeriodCardContentTests: XCTestCase {
  private let campus = "Talk with you in person on their campus"
  private let offCampus = "Talk with you in person away from their campus"
  private let message = "Call, text, email or DM you"
  private let dependsOnGrade =
    "Depends on your grade and sport. The NCAA also sets the first date coaches can contact you."
  private let askTheCoach = "Email the coach, and ask when you can talk or visit campus."

  private func card(
    _ day: String = "2026-12-29", division: Division? = .d1, sport: String? = "Baseball", gender: String? = "male",
    graduationYear: Int? = nil, pickedGender: String? = nil, pickedSubdivision: FootballSubdivision? = nil,
    rules: [ContactWindowRule] = []
  ) -> PeriodCardContent {
    PeriodCardContent.make(
      division: division, athlete: PeriodAthlete(sport: sport, gender: gender, graduationYear: graduationYear),
      pickedGender: pickedGender, pickedSubdivision: pickedSubdivision, contactRules: rules,
      now: DateFormatting.parseDateOnly(day)!)
  }

  private func rule(
    sport: String = "baseball", division: String = "D1", gender: String? = nil, source: String? = "https://example.test/rule"
  ) -> ContactWindowRule {
    ContactWindowRule(
      sport: sport, division: division, ruleKind: "date_before_grade", reference: "junior", windowDate: "Aug 1",
      notes: nil, gender: gender, sourceUrl: source, lastVerifiedOn: "2026-12-30")
  }

  /// The day is the family's, not UTC's: half past eleven on Jan 6 in Los Angeles is already Jan 7 in UTC.
  func test_todayIsTheDayWhereTheFamilyIs() throws {
    let losAngeles = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
    let kiritimati = try XCTUnwrap(TimeZone(identifier: "Pacific/Kiritimati"))
    func label(_ instant: String, _ zone: TimeZone) throws -> String? {
      PeriodCardContent.make(
        division: .d1, athlete: PeriodAthlete(sport: "Baseball", gender: "male"),
        now: try XCTUnwrap(ISO8601DateFormatter().date(from: instant)), timeZone: zone
      ).period?.label
    }

    XCTAssertEqual(try label("2027-01-07T07:30:00Z", losAngeles), "Quiet period")
    XCTAssertEqual(try label("2027-01-06T10:30:00Z", kiritimati), "Dead period")
  }

  /// The card passes no zone, so the default has to be the phone's.
  func test_withoutAZone_todayIsThePhonesDay() {
    for (offset, expected) in [(-1800.0, "Quiet period"), (1800.0, "Dead period")] {
      let midnight = DateFormatting.parseDateOnly("2027-01-07")!
      let content = PeriodCardContent.make(
        division: .d1, athlete: PeriodAthlete(sport: "Baseball", gender: "male"),
        now: midnight.addingTimeInterval(offset))
      XCTAssertEqual(content.period?.label, expected)
    }
  }

  // MARK: - Period

  func test_quietPeriod_showsItsEnd_whatIsNext_bothListsAndOneSuggestion() {
    let content = card()

    XCTAssertEqual(content.period, PeriodCardContent.Period(
      label: "Quiet period",
      through: "Through Jan 6, 2027",
      next: "Next: Dead period, Jan 7 to Jan 10",
      can: [message, campus],
      cannot: [offCampus, "Watch you compete in person or visit your school"],
      notes: []))
    XCTAssertEqual(
      content.suggestion,
      "Ask about visiting campus. That's the only place the NCAA lets coaches talk with athletes in person right now.")
    XCTAssertNil(content.message)
    XCTAssertNil(content.question)
  }

  func test_sourcesCarryTheDayTheyWereChecked() {
    let sources = card().sources

    XCTAssertEqual(sources.map(\.label), ["NCAA dates", "NCAA rules"])
    XCTAssertEqual(sources.map { PeriodCardContent.longDay($0.verifiedOn) }, ["Dec 29, 2026", "Dec 30, 2026"])
    XCTAssertEqual(PeriodCardContent.disclaimer, "Rules change. Confirm with the NCAA or the school.")
  }

  func test_shutdown_allowsNothing_andSuggestsADraft() {
    let content = card("2026-12-25")

    XCTAssertEqual(content.period?.can, [])
    XCTAssertEqual(content.period?.cannot.count, 4)
    XCTAssertEqual(
      content.suggestion,
      "Write your message now and save it as a draft in your email app. Send it after Dec 27.")
  }

  func test_deadPeriod_keepsMessages_andPlansVisitsForLater() {
    let content = card("2027-01-08")

    XCTAssertEqual(content.period?.can, [message])
    XCTAssertEqual(content.suggestion, "Send the coach an email or a text. Plan campus visits for after Jan 10.")
  }

  func test_contactPeriod_suggestsSendingASchedule() {
    let content = card("2026-12-10", sport: "Football", pickedSubdivision: .FCS)

    XCTAssertEqual(content.period?.label, "Contact period")
    XCTAssertEqual(content.suggestion, "Email the coach your schedule, so they know when and where you compete.")
  }

  func test_aSportThatBarsWatching_suggestsATalk_andShowsItsNote() {
    let content = card("2027-01-10", sport: "Lacrosse")

    XCTAssertTrue(content.period?.can.contains(offCampus) ?? false)
    XCTAssertEqual(content.period?.notes, ["Men's lacrosse coaches can't watch athletes compete during this contact period."])
    XCTAssertEqual(content.suggestion, "Email the coach, and ask about a good time to talk.")
  }

  func test_womensBasketballInJuly_barsCampusTalk_whateverTheVisitLimitSays() {
    let content = card("2027-07-10", sport: "Basketball", gender: "female")

    XCTAssertEqual(content.period?.label, "Evaluation period")
    XCTAssertTrue(content.period?.cannot.contains(campus) ?? false)
    XCTAssertTrue(content.period?.cannot.contains(message) ?? false)
    XCTAssertFalse(content.period?.can.contains(campus) ?? true)
    XCTAssertTrue(content.suggestion?.contains("draft") ?? false)
  }

  func test_theGraduationYearReachesTheSportsSeniorException() {
    func offCampusAllowed(_ graduationYear: Int) -> Bool {
      card("2026-09-15", sport: "Basketball", gender: "female", graduationYear: graduationYear)
        .period?.can.contains(offCampus) ?? false
    }

    XCTAssertTrue(offCampusAllowed(2027))
    XCTAssertFalse(offCampusAllowed(2028))
  }

  func test_datesThatRunOut_sayAtLeast_andNameNoNextPeriod() {
    let content = card("2027-07-20")

    XCTAssertEqual(content.period?.through, "Through at least Jul 31, 2027")
    XCTAssertNil(content.period?.next)
  }

  func test_aOneDayPeriodComingUp_isNamedWithItsOneDay() {
    XCTAssertEqual(card("2027-05-05", sport: "Basketball").period?.next, "Next: Dead period, May 9")
  }

  func test_aLastPeriodComingUp_namesOnlyItsStart() {
    XCTAssertEqual(card("2027-07-04").period?.next, "Next: Contact period, starting Jul 6")
  }

  func test_afterTheSeasonsData_thereIsNoPeriod() {
    let content = card("2027-08-01")

    XCTAssertEqual(content.message, "We don't have this season's dates yet. Check the NCAA's site for the current period.")
    XCTAssertNil(content.period)
    XCTAssertNil(content.suggestion)
    XCTAssertEqual(content.sources.map(\.label), ["NCAA dates", "NCAA rules"])
  }

  func test_aDayTheNcaaDoesNotList_saysSo() {
    let content = card(sport: "Tennis")

    XCTAssertTrue(content.message?.hasPrefix("The NCAA doesn't set a period for this sport today.") ?? false)
    XCTAssertNil(content.period)
    XCTAssertEqual(content.suggestion, askTheCoach)
  }

  func test_rulesWeDoNotKnow_areNeverListedAsAllowed() {
    let unknown = RecruitingRules.activityPermissions(type: "mystery", day: "2026-12-29")

    let lists = PeriodCardContent.activities(unknown, messagesOpenOn: DateFormatting.parseDateOnly("2027-08-01"))
    XCTAssertEqual(lists.can, [])
    XCTAssertEqual(lists.cannot, [])
    XCTAssertEqual(
      PeriodCardContent.suggestion(unknown, end: "2027-01-01", messagesOpenOn: nil),
      "Ask the coach or the school what's allowed right now.")
  }

  // MARK: - Divisions and missing details

  func test_divisionsWithoutACalendarNeverShowAPeriod() {
    let expected: [Division?: (text: String, sources: [String])] = [
      .d3: ("Division III has no recruiting calendar, but contact rules still apply.", ["NCAA rules"]),
      .naia: ("The NAIA has no recruiting calendar, but contact rules still apply.", ["NAIA guide"]),
      .juco: ("We don't have recruiting calendar information for junior colleges.", []),
      Division?.none: ("We don't know this school's division, so we can't show its recruiting period.", [])
    ]
    for (division, (text, sources)) in expected {
      let suggestion = division == nil ? nil : askTheCoach
      for day in ["2026-12-25", "2026-12-29", "2027-01-08"] {
        // No sport needed either: nothing here depends on it.
        for sport in ["Baseball", nil] {
          let content = card(day, division: division, sport: sport)
          XCTAssertEqual(content.message, text, "\(String(describing: division)) \(day)")
          XCTAssertNil(content.period)
          XCTAssertNil(content.firstContact)
          XCTAssertNil(content.question)
          XCTAssertEqual(content.sources.map(\.label), sources)
          XCTAssertEqual(content.suggestion, suggestion)
          XCTAssertFalse(content.isSportMissing)
        }
      }
    }
  }

  func test_aMissingOrUnknownSport_saysWhatIsMissing() {
    for division in [Division.d1, .d2] {
      for sport in [nil, "Quidditch"] {
        let content = card(division: division, sport: sport)

        XCTAssertEqual(content.message, "We need the athlete's sport to show this school's recruiting period.")
        XCTAssertTrue(content.isSportMissing)
        XCTAssertNil(content.period)
        XCTAssertNil(content.suggestion)
      }
    }
  }

  func test_unknownGender_asksAndShowsNoPeriodUntilAnswered() {
    for gender in [nil, "other", "prefer_not_to_say"] {
      let content = card(sport: "Basketball", gender: gender)

      XCTAssertEqual(content.question, .gender(sport: "Basketball"))
      XCTAssertEqual(content.question?.prompt, "Men's and women's basketball have different dates. Which team?")
      XCTAssertNil(content.period)
      XCTAssertNil(content.message)
      XCTAssertNil(content.suggestion)
    }

    let womens = card(sport: "Basketball", gender: nil, pickedGender: "female")
    XCTAssertEqual(womens.period?.label, "Evaluation period")
    XCTAssertEqual(womens.question, .gender(sport: "Basketball"), "the buttons stay, so the pick can change")
  }

  func test_aSavedGender_beatsAStrayPick() {
    let content = card(sport: "Basketball", gender: "female", pickedGender: "male")

    XCTAssertEqual(content.period?.label, "Evaluation period")
    XCTAssertNil(content.question)
  }

  func test_divisionOneFootball_asksWhichSubdivision() {
    let unanswered = card("2026-12-10", sport: "Football")
    XCTAssertEqual(unanswered.question, .subdivision)
    XCTAssertTrue(unanswered.question?.prompt.hasPrefix("FBS and FCS football have different dates.") ?? false)
    XCTAssertNil(unanswered.period)

    XCTAssertEqual(card("2026-12-10", sport: "Football", pickedSubdivision: .FBS).period?.label, "Dead period")
    XCTAssertEqual(card("2026-12-10", sport: "Football", pickedSubdivision: .FCS).period?.label, "Contact period")
    XCTAssertNil(card(division: .d2, sport: "Football").question, "Division II has one football calendar")
  }

  // MARK: - First contact

  func test_divisionTwo_messagesInAnyGrade_whateverStoredRowsSay() {
    let content = card(division: .d2, graduationYear: 2030, rules: [rule(sport: "*", division: "D2")])

    XCTAssertEqual(content.firstContact?.text, RecruitingRules.d2FirstContactText)
    XCTAssertEqual(content.firstContact?.url, RecruitingRules.d2FirstContactSource.url)
    XCTAssertEqual(content.firstContact?.verifiedOn, "2026-12-30")
    XCTAssertTrue(content.period?.can.contains(message) ?? false)
  }

  func test_divisionOne_withoutACheckedDate_neverGuessesOne() {
    let cases: [(Int?, [ContactWindowRule])] = [(2029, []), (2029, [rule(source: nil)]), (nil, [rule()])]
    for (graduationYear, rules) in cases {
      let content = card(graduationYear: graduationYear, rules: rules)

      XCTAssertEqual(content.firstContact?.text, dependsOnGrade)
      XCTAssertNil(content.firstContact?.verifiedOn)
      XCTAssertTrue(content.period?.can.contains(message) ?? false)
    }
    XCTAssertEqual(card().firstContact?.url, RecruitingRules.periodRulesSource.url)
  }

  func test_aCheckedDateNotYetReached_movesMessagesToCant() {
    let content = card(graduationYear: 2029, rules: [rule()])

    XCTAssertEqual(
      content.firstContact?.text,
      "For your grade and sport, coaches can't call or message you until Aug 1, 2027. You can write to them first.")
    XCTAssertEqual(content.firstContact?.url, "https://example.test/rule")
    XCTAssertEqual(content.firstContact?.verifiedOn, "2026-12-30")
    XCTAssertEqual(content.period?.can, [campus])
    XCTAssertEqual(content.period?.cannot.first, "\(message), until Aug 1, 2027")
    XCTAssertEqual(
      content.suggestion,
      "Email the coach so they know who you are. They can't write back until Aug 1, 2027.")
  }

  func test_onceMessagesAreOpen_onlyTalkingInPersonStillDepends() {
    let content = card(graduationYear: 2027, rules: [rule()])

    XCTAssertEqual(content.firstContact?.text, "Talking in person: depends on your grade and sport.")
    XCTAssertNil(content.firstContact?.verifiedOn)
    XCTAssertTrue(content.period?.can.contains(message) ?? false)
  }

  func test_aRuleThatDiffersByGender_saysNothingWithoutOne() {
    // A general row would otherwise answer for an athlete whose gender we don't have.
    let rules = [rule(gender: "female"), rule(sport: "*")]

    let unknown = card(gender: nil, graduationYear: 2029, rules: rules)
    XCTAssertEqual(unknown.firstContact?.text, dependsOnGrade)
    XCTAssertTrue(unknown.period?.can.contains(message) ?? false)

    XCTAssertTrue(card(gender: "male", graduationYear: 2029, rules: rules).firstContact?.text.contains("Aug 1") ?? false)
  }

  /// The pick on the card, not the saved blank, chooses the contact rule.
  func test_thePickedTeam_choosesTheContactRule() {
    let rules = [rule(sport: "basketball", gender: "female")]
    let content = card(
      sport: "Basketball", gender: nil, graduationYear: 2029, pickedGender: "female", rules: rules)

    XCTAssertTrue(content.firstContact?.text.contains("until Aug 1, 2027") ?? false)
  }
}
