import XCTest
@testable import TheRecruitingCompass

/// The JSON pages are real camp pages captured from Safari on 2026-12-22, cut down, with people's names, emails, phone
/// numbers and links replaced.
@MainActor
final class SharedPageParserTests: XCTestCase {
  nonisolated deinit {}

  private struct Fixture: Decodable {
    let url: URL
    let page: SharedPage
  }

  private struct Dated {
    let source: String
    var name = ""
    let start: String
    let end: String

    init(_ source: String, name: String = "", _ start: String, _ end: String? = nil) {
      self.source = source
      self.name = name
      self.start = start
      self.end = end ?? start
    }
  }

  private struct Placed {
    let source: String
    let place: [String]

    init(_ source: String, _ address: String, _ city: String, _ state: String) {
      self.source = source
      place = [address, city, state]
    }
  }

  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    return calendar
  }

  private func day(_ text: String) -> Date {
    let parts = text.split(separator: "-").compactMap { Int($0) }
    return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
  }

  private func parse(fixture name: String) throws -> EventDraft {
    let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"), name)
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: file))
    return SharedPageParser.draft(
      page: fixture.page, title: fixture.page.title, url: fixture.url, sharedAt: day("2026-12-22"))
  }

  private func parse(_ text: String, headings: [String] = ["Winter Camp"], title: String = "Camps") -> EventDraft {
    SharedPageParser.draft(
      page: SharedPage(title: title, headings: headings, text: text), title: title,
      url: URL(string: "https://example.com/camp"), sharedAt: day("2026-12-22"))
  }

  private func ranges(_ draft: EventDraft) -> [String] {
    draft.dateChoices.map { choice in
      [choice.start, choice.end].compactMap { $0 }.map {
        let parts = calendar.dateComponents([.year, .month, .day], from: $0)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
      }.joined(separator: "/")
    }
  }

  // MARK: Camp pages that fill in a date

  func test_pagesWithOneClearEvent_fillInNameAndDate() throws {
    let expected = [
      Dated("ryzer-three-prices", name: "January Prospect Camp", "2027-01-30"),
      Dated("ryzer-single-price", name: "Prospect Showcase Camp", "2027-01-09"),
      Dated("ryzer-no-event-date-label", name: "Winter Prospect Camp", "2027-01-23", "2027-01-24"),
      Dated("ryzer-optional-add-on", name: "MLK Elite Prospect Camp", "2027-01-18"),
      Dated("ryzer-series", name: "Winter Camp", "2027-01-17"),
      Dated("ryzer-refund-date", name: "Winter Prospect Camp", "2027-01-16"),
      Dated("ryzer-plain", name: "Prospect Day", "2027-02-07"),
      Dated("ryzer-date-range", name: "Southern California ID Camp", "2027-02-06", "2027-02-07"),
      Dated("ryzer-no-fee-breakdown", name: "Winter ID Camp | Field Players", "2027-01-02", "2027-01-03"),
      Dated("showcase-labeled", name: "Showball Showcase Camp I", "2027-01-16", "2027-01-17")
    ]
    for page in expected {
      let draft = try parse(fixture: page.source)
      XCTAssertEqual(draft.data.name, page.name, page.source)
      XCTAssertEqual(draft.data.startDate, day(page.start), page.source)
      XCTAssertEqual(draft.data.endDate, day(page.end), page.source)
      XCTAssertEqual(draft.dateChoices, [], page.source)
    }
  }

  // MARK: Pages that leave the date to the user

  func test_pageThatDisagreesWithItself_offersBothDates() throws {
    let draft = try parse(fixture: "ryzer-dates-disagree")
    XCTAssertEqual(draft.data.name, "Elite Camp")
    XCTAssertNil(draft.data.startDate)
    XCTAssertNil(draft.data.endDate)
    XCTAssertEqual(ranges(draft), ["2027-06-27", "2027-06-28"])
  }

  func test_pageWithNoDateLabel_fillsInTheNameAndOffersTheDate() throws {
    let draft = try parse(fixture: "showcase-hotel-dates")
    XCTAssertEqual(draft.data.name, "19th Annual World POWER SHOWCASE")
    XCTAssertNil(draft.data.startDate)
    XCTAssertTrue(ranges(draft).contains("2027-01-16/2027-01-18"))
  }

  func test_listPages_leaveNameAndDateBlankAndOfferEveryDate() throws {
    let expected = [
      "list-two-camps": ["2027-01-24", "2027-02-20"],
      "list-six-sessions": ["2027-01-10", "2027-01-16"],
      "list-nine-camps": [
        "2027-01-11", "2027-01-16", "2027-01-16/2027-01-17", "2027-01-17", "2027-01-18", "2027-01-25", "2027-02-01",
        "2027-02-08", "2027-02-15"
      ]
    ]
    for (fixture, dates) in expected {
      let draft = try parse(fixture: fixture)
      XCTAssertEqual(draft.data.name, "", fixture)
      XCTAssertNil(draft.data.startDate, fixture)
      XCTAssertEqual(ranges(draft), dates, fixture)
    }
  }

  func test_listPages_showTheTextNearEachDate() throws {
    let camps = try parse(fixture: "list-two-camps").dateChoices.map(\.context)
    XCTAssertTrue(camps[0].contains("2027 January Camp"), camps[0])
    XCTAssertTrue(camps[1].contains("2027 February Camp"), camps[1])

    let clinics = try parse(fixture: "list-nine-camps").dateChoices.map(\.context)
    XCTAssertEqual(clinics[0], "UCF Nights with the Knights Clinics - Session 1")
    XCTAssertTrue(clinics[1].contains("UCF January Pitching Camp"), clinics[1])
    XCTAssertTrue(clinics[2].contains("UCF January Prospect Camp"), clinics[2])
  }

  // MARK: Dates

  func test_deadlineIsNeverFilledInOrOffered() {
    for line in [
      "REGISTER BY\nJan 22, 2027 11:59pm CST", "Registration Ends: 01/22/2027", "Registration deadline: January 22, 2027",
      "Last Day to Book: Friday, January 22, 2027", "Refunds until January 22, 2027", "Posted January 22, 2027",
      "Save $5 if registered before January 22nd, 2027"
    ] {
      let draft = parse("Winter Camp\n\(line)")
      XCTAssertNil(draft.data.startDate, line)
      XCTAssertEqual(draft.dateChoices, [], line)
    }
  }

  func test_conflictingRange_isNeverFilledIn() {
    let draft = parse("Winter Camp\nDate: November 11, 2027 - November 12, 2026")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(ranges(draft), ["2027-11-11"])
  }

  func test_dateWithoutAYear_isOfferedButNotFilledIn() {
    let draft = parse("Winter Camp\nDate: January 23rd")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(ranges(draft), ["2027-01-23"])
  }

  func test_pastDates_areIgnored() {
    let draft = parse("Winter Camp\nDate: January 23, 2026")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(draft.dateChoices, [])
  }

  func test_dateFarFromHeadingAndLabel_isOfferedButNotFilledIn() {
    let draft = parse("Winter Camp\nOne\nTwo\nThree\nFour\nWe play State on January 23, 2027")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(ranges(draft), ["2027-01-23"])
  }

  func test_dateFormats() {
    let formats = [
      Dated("Jan 9, 2027", "2027-01-09", "2027-01-09"),
      Dated("JANUARY 9TH, 2027", "2027-01-09", "2027-01-09"),
      Dated("May 7, 2027", "2027-05-07", "2027-05-07"),
      Dated("January 16–17, 2027", "2027-01-16", "2027-01-17"),
      Dated("Jan. 16-18, 2027", "2027-01-16", "2027-01-18"),
      Dated("January 30 - February 1, 2027", "2027-01-30", "2027-02-01"),
      Dated("December 30 - January 2, 2027", "2026-12-30", "2027-01-02"),
      Dated("Saturday, January 16 & 17, 2027", "2027-01-16", "2027-01-17"),
      Dated("Jan 2, 2027 to Jan 3, 2027", "2027-01-02", "2027-01-03"),
      Dated("Saturday, January 16, 2027 - Sunday, January 17, 2027", "2027-01-16", "2027-01-17"),
      Dated("Saturday & Sunday, January 16-17, 2027", "2027-01-16", "2027-01-17"),
      Dated("Sat 01/16/27 - Sun 01/17/27", "2027-01-16", "2027-01-17"),
      Dated("01/16/27 - 01/17/27", "2027-01-16", "2027-01-17"),
      Dated("01/10/2027", "2027-01-10", "2027-01-10"),
      Dated("January 10, 2027 - 9:00 AM", "2027-01-10", "2027-01-10")
    ]
    for format in formats {
      let draft = parse("Winter Camp\nDate: \(format.source)")
      XCTAssertEqual(draft.data.startDate, day(format.start), format.source)
      XCTAssertEqual(draft.data.endDate, day(format.end), format.source)
    }
  }

  func test_impossibleDate_isIgnored() {
    let draft = parse("Winter Camp\nDate: February 31, 2027")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(draft.dateChoices, [])
  }

  // MARK: Wording that must not fill in a wrong date

  func test_rangeWithATypoInItsYear_isNotFilledIn() {
    for text in [
      "Date: November 11, 2026 - November 12, 2027", "January 16, 2026 - January 17, 2027",
      "Date: January 5, 2027 - November 12, 2027"
    ] {
      XCTAssertNil(parse("Winter Camp\n\(text)").data.startDate, text)
    }
  }

  func test_deadlineWording_isNeitherFilledInNorOffered() {
    for text in [
      "Register online through January 10, 2027", "Registration open until January 10, 2027",
      "Sign up by January 10, 2027", "RSVP by January 10, 2027", "Price increases January 10, 2027",
      "Early Bird Deadline:\nJanuary 10, 2027", "Application Deadline\nJanuary 10, 2027", "Payment due:\nJanuary 10, 2027",
      "Submit your waiver before Friday, January 10, 2027", "January 10, 2027 11:59pm CST"
    ] {
      let draft = parse("Winter Camp | January 16th\n\(text)", headings: ["Winter Camp | January 16th"])
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertEqual(ranges(draft), ["2027-01-16"], text)
    }
  }

  func test_unknownWordingBeforeADateUnderTheHeading_isOnlyOffered() {
    for text in [
      "Scholarship forms go out January 10, 2027", "Balance: January 10, 2027", "Open house:\nJanuary 10, 2027",
      "Saturday, 1/16\nJanuary 10, 2027"
    ] {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertTrue(ranges(draft).contains("2027-01-10"), text)
    }
  }

  func test_headingWithAnotherDay_blocksALabeledDate() {
    let draft = parse("Winter Camp | January 16th\nDate: January 10, 2027", headings: ["Winter Camp | January 16th"])
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(ranges(draft), ["2027-01-10", "2027-01-16"])
  }

  func test_dayItWasShared_countsOnlyWithALabel() {
    let article = "LSU Announces Winter Camp\nDecember 22, 2026\nLSU will host its winter camp next month."
    XCTAssertNil(parse(article, headings: ["LSU Announces Winter Camp"]).data.startDate)
    XCTAssertEqual(parse("Winter Camp\nEvent Date: December 22, 2026").data.startDate, day("2026-12-22"))
  }

  func test_numberAfterAFullDate_isNotItsEndDay() {
    for text in ["14U", "13U/14U Session", "30 spots", "12 noon", "10-2"] {
      let draft = parse("Winter Camp\nDate: January 9, 2027 - \(text)")
      XCTAssertEqual(draft.data.startDate, day("2027-01-09"), text)
      XCTAssertEqual(draft.data.endDate, day("2027-01-09"), text)
    }
  }

  func test_clockTimeAfterADate_isNotItsEndDay() {
    XCTAssertEqual(ranges(parse("Winter Camp\nJanuary 9 - 10:30")), ["2027-01-09"])
  }

  func test_dateWithNoLabelOfItsOwn_isOnlyOffered() {
    for text in [
      "January 10, 2027", "Applications open\nJanuary 10, 2027", "Registration Start\nJanuary 10, 2027", "On sale\nJanuary 10, 2027",
      "January 10, 2027 - Applications open", "January 10, 2027: Final payment", "January 10, 2027\nStart Date: January 16, 2027",
      "2027-01-16\nJanuary 10, 2027", "Registration is open\nJanuary 10, 2027\nFebruary 20, 2027",
      "January 10, 2027 (early bird ends Jan 2)\nJanuary 30, 2027", "Registration Now Open!\nJanuary 10, 2027",
      "Date: Applications open January 10, 2027"
    ] {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertTrue(ranges(draft).contains("2027-01-10"), text)
    }
  }

  func test_labeledDateBesideADeadline_isFilledIn() {
    for text in [
      "Registration Now Open!\nDate: January 16, 2027", "No refunds\nWhen: January 16, 2027",
      "Date: January 16, 2027. Register by January 10, 2027.", "Date: January 16, 2027 (early bird ends Jan 2)",
      "December 10, 2026\nLSU hosts a camp.\nMore\nDate: January 16, 2027"
    ] {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertEqual(draft.data.startDate, day("2027-01-16"), text)
      XCTAssertEqual(draft.data.endDate, day("2027-01-16"), text)
    }
  }

  func test_labeledDateThatMayBeADeadline_isOnlyOffered() {
    for text in [
      "Date: January 10, 2027 registration deadline", "Date: January 10, 2027 11:59pm",
      "Dates: January 10, 2027 registration opens, January 16, 2027 camp"
    ] {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertTrue(ranges(draft).contains("2027-01-10"), text)
    }
  }

  func test_secondDateFollowedByAColon_isOfferedToo() {
    let pages = [
      "Dates\nJune 7, 2027: Session 1\nJune 14: Session 2": ["2027-06-07", "2027-06-14"],
      "Dates\nJanuary 10, 2027: Applications open\nJanuary 20: Camp": ["2027-01-10", "2027-01-20"],
      "Date: June 7, 2027\nJune 7-9: full camp": ["2027-06-07", "2027-06-07/2027-06-09"],
      "June 7: Youth Camp\nJune 14: Elite Camp": ["2027-06-07", "2027-06-14"]
    ]
    for (text, dates) in pages {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertEqual(ranges(draft), dates, text)
    }
  }

  func test_secondDateInAnUnreadableForm_blocksTheLabeledOne() {
    for text in [
      "OR 6/14", "Camp 2: 14 June 2027", "Camp 2: 14th of June", "Session 2: 2027-06-14", "Saturday, 6/14",
      "Overnight option 6/14, no refunds", "Camp 2: 6.14.27", "Camp 2: 6-14-2027", "Again on Tuesday the 14th",
      "Session 2 June 14, 2027 (no refunds)", "Session 2: June 14 (no refunds)", "Moved to Monday, June 14 due to weather",
      "Camp 2: 14 May 2028", "Camp 2: 14-Jun-2027", "Camp 2: Jun-14", "Camp 2: June14", "Camp 2: June the 14th", "Camp 2: May-14"
    ] {
      let draft = parse("Winter Camp\nDate: June 7, 2027\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertTrue(ranges(draft).contains("2027-06-07"), text)
    }
    for text in ["June 7-10, 2027 & 14-17", "June 7, 2027 + 14", "June 7/8, 2027", "6/7/27 or 14"] {
      XCTAssertNil(parse("Winter Camp\nDates: \(text)").data.startDate, text)
    }
  }

  func test_numbersThatAreNotDates_doNotBlockTheLabeledOne() {
    for text in [
      "Open 24/7", "1/2 day option", "Up to 5 may attend", "Register by 1/10", "REGISTER BY\n1/10", "Lunch at 12:15",
      "Call 555-12-3456", "3 separate sessions", "10 marked fields", "January 9, 2027 is the last day to register"
    ] {
      XCTAssertEqual(parse("Winter Camp\nDate: January 16, 2027\n\(text)").data.startDate, day("2027-01-16"), text)
    }
  }

  func test_dateLabelUnderDeadlineWording_isOnlyOffered() {
    for text in [
      "Registration deadline\nDate: January 10, 2027", "Refund deadline\nDate: January 10, 2027",
      "RSVP by\nDate: January 10, 2027", "Posted\nDate: January 10, 2027",
      "Registration Deadline\nDate\nJanuary 10, 2027"
    ] {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertEqual(ranges(draft), ["2027-01-10"], text)
    }
  }

  func test_labeledDateWithOtherWording_isOnlyOffered() {
    for text in [
      "Event Date\nApplications open January 10, 2027", "Date: January 10, 2027 - last chance to register",
      "Date: January 10, 2027 cutoff", "Date: January 10, 2027 POSTPONED", "Dates\nJanuary 10, 2027: Applications open",
      "Date: January 10, 2027\nThis camp is postponed", "Date: January 10, 2027\nThis camp will be rescheduled",
      "Date: January 10, 2027\nNew date to be announced"
    ] {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertEqual(ranges(draft), ["2027-01-10"], text)
    }
  }

  func test_cancelledCamp_isOnlyOffered() {
    for text in [
      "Date: January 10, 2027\nThis camp has been cancelled", "Camp cancelled\nLocation: Boise, ID\nDate: January 10, 2027",
      "CANCELED\nDate: January 10, 2027", "Date: January 10, 2027 CANCELLED", "Date: January 10, 2027\nCancelled due to weather"
    ] {
      let draft = parse("Winter Camp\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertEqual(ranges(draft), ["2027-01-10"], text)
    }
  }

  func test_cancellationPolicy_doesNotBlockTheLabeledDate() {
    for text in [
      "Deposit will be refunded if camp is cancelled or in case of injury", "Registrations cancelled by January 2 get a credit",
      "Orders cannot be canceled", "Cancellation policy: no refunds"
    ] {
      XCTAssertEqual(parse("Winter Camp\nDate: January 10, 2027\n\(text)").data.startDate, day("2027-01-10"), text)
    }
  }

  func test_dateLabelUnderDeadlineWording_withItsOwnDeadline_isOnlyOffered() {
    let draft = parse("Winter Camp\nRegistration deadline\nDate: January 16, 2027, register by January 10, 2027")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(ranges(draft), ["2027-01-16"])
  }

  func test_labelsThatDisagree_offerBoth() {
    let draft = parse("Winter Camp\nDates: January 9-11, 2027\nDate: January 10, 2027")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(ranges(draft), ["2027-01-09/2027-01-11", "2027-01-10"])
  }

  func test_seriesListedBelow_countsOnlyWhenItNamesTheLabeledDay() {
    let label = "Winter Camp\nDate: January 17, 2027"
    XCTAssertEqual(parse("\(label)\nDates: January 10th, 17th, 24th").data.startDate, day("2027-01-17"))
    XCTAssertNil(parse("\(label)\nJanuary 17th: Check-in\nJanuary 24th: Session 2").data.startDate)
    XCTAssertNil(parse("\(label)\nJanuary 17th: Session 2\nJanuary 3rd: Session 1").data.startDate)
  }

  func test_laterFullDateOnTheLineThatNamesTheLabeledDay_blocksIt() {
    let text = "Winter Camp\nDate: January 10, 2027\nJanuary 10 and January 20, 2027 (no refunds)"
    XCTAssertNil(parse(text).data.startDate)
  }

  func test_wordEndingInAMonth_isNotADate() {
    XCTAssertEqual(
      parse("Winter Camp\nDate: January 17, 2027\nGrammar 10, 2028 edition").data.startDate, day("2027-01-17"))
  }

  func test_datesThatAreNotForTheEvent_areNotOffered() {
    for text in [
      "Born after January 10, 2027", "Cancel before Sunday, January 10, 2027", "Cancellations: January 10, 2027",
      "Published January 10, 2027", "Updated January 10, 2027", "Offer expires January 10, 2027", "RSVP January 10, 2027",
      "Copyright January 10, 2027", "Rain date: January 10, 2027", "Make-up date: January 10, 2027"
    ] {
      XCTAssertEqual(parse("Winter Camp\n\(text)").dateChoices, [], text)
    }
  }

  func test_oneDayOfAnOfferedRange_isNotOfferedAgain() {
    XCTAssertEqual(ranges(parse("Winter Camp\nJanuary 23-24, 2027\nJanuary 23rd check-in")), ["2027-01-23/2027-01-24"])
  }

  func test_choices_areCappedAndTheirTextShortened() {
    let lines = (1...20).map { "January \($0), 2027 \(String(repeating: "camp ", count: 40))" }
    let choices = parse("Winter Camp\n" + lines.joined(separator: "\n")).dateChoices
    XCTAssertEqual(choices.count, 12)
    XCTAssertTrue(choices.allSatisfy { $0.context.count <= 91 })
  }

  func test_optionalExtras_areNotPartOfTheCost() {
    XCTAssertEqual(parse("Winter Camp\nCost: $125\nOptional lunch: $15").data.cost, "125")
  }

  func test_labelStyles() {
    for text in [
      "Date & Time: January 16, 2027 9am", "Date/Time: January 16, 2027", "Date\tJanuary 16, 2027", "Date - January 16, 2027",
      "Date and Time\nJanuary 16, 2027", "Date: Sat., January 16, 2027"
    ] {
      XCTAssertEqual(parse("Winter Camp\n\(text)").data.startDate, day("2027-01-16"), text)
    }
  }

  func test_rangeWithoutAYearThatRunsLonger_blocksTheLabeledDay() {
    for text in ["This two day camp runs January 16th-17th", "Day 1: January 16th\nDay 2: January 17th"] {
      let draft = parse("Winter Camp\nEVENT DATE(S)\nJan 16, 2027\nAbout\n\(text)")
      XCTAssertNil(draft.data.startDate, text)
      XCTAssertEqual(draft.data.name, "Winter Camp", text)
      XCTAssertEqual(ranges(draft).count, 2, text)
    }
  }

  func test_veryLongLine_isReadQuickly() {
    let start = Date()
    for line in [
      "Date: January 16, 2027\n" + String(repeating: "June 7, 2027 & ", count: 4_000),
      "Cost: " + String(repeating: "(", count: 60_000), "Location\n" + String(repeating: "a -b ", count: 12_000),
      String(repeating: "January 16, 2027 ", count: 3_700)
    ] {
      _ = parse("Winter Camp\n\(line)")
    }
    XCTAssertLessThan(Date().timeIntervalSince(start), 2)
  }

  /// Short on purpose: an ambiguous pattern takes about seven times longer for every two repeats added.
  func test_repeatedWeekdays_areReadQuickly() {
    let start = Date()
    _ = parse("Winter Camp\nDate: \(String(repeating: "mon", count: 18))! January 10, 2027")
    XCTAssertLessThan(Date().timeIntervalSince(start), 2)
  }

  func test_labeledPastDate_isNotReplacedByAnother() {
    XCTAssertNil(parse("Winter Camp\nDate: December 12, 2026\nRain date: January 9, 2027").data.startDate)
    XCTAssertNil(parse("Winter Camp\nDate: December 12, 2026\nJanuary 9, 2027").data.startDate)
  }

  func test_oneDayLabelOnATwoDayCamp_offersBoth() {
    let draft = parse("Winter Camp\nEVENT DATE(S)\nJan 16, 2027\nAbout\nThis two day camp runs January 16-17, 2027")
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(ranges(draft), ["2027-01-16", "2027-01-16/2027-01-17"])
  }

  func test_listOfDaysAcrossNewYear_getsTheRightYears() {
    XCTAssertEqual(ranges(parse("Winter Camp\nDates: December 28 & January 9, 2027")), ["2026-12-28", "2027-01-09"])
  }

  // MARK: Wording that must not fill in a wrong cost or place

  func test_costWithSeveralPrices_isLeftBlank() {
    for text in [
      "Cost: $125-175", "Cost: $125 to $175", "Cost: $250 commuter\n$375 overnight", "Cost: Early bird $150\nRegular $200",
      "Cost: $75/day", "Cost: $50 each session", "Cost: starting at $99", "Cost: $150 before January 5",
      "Cost: $150 until January 5", "Cost: $150 if paid by January 5", "Cost: $125/150",
      "Cost: $125 commuter\nIncludes lunch\nOvernight: $250", "Cost: $125\nIncludes lunch\nOvernight: $250",
      "Price: $25 off for teammates", "Cost: $50 discount for siblings"
    ] {
      XCTAssertEqual(parse("Winter Camp\n\(text)").data.cost, "", text)
    }
  }

  func test_place_ignoresAnOrganizersAddress() {
    let pages = [
      Placed("LOCATION\nAllendale, MI\nABC Sports, 2591 Dallas Pkwy, Frisco, TX 75034", "", "Allendale", "MI"),
      Placed("Location: Smith Field, Boise, ID\nMail checks to: 100 Main St, Frisco, TX 75034", "", "Boise", "ID"),
      Placed("Location: Smith Field, Boise, ID\nABC Sports, 2591 Dallas Pkwy, Frisco, TX 75034", "", "Boise", "ID"),
      Placed("Where: Dona Larsen Park, Boise, ID\nABC Sports, 2591 Dallas Pkwy, Frisco, TX 75034", "", "Boise", "ID"),
      Placed("Venue: Smith Stadium, Boise, ID\nContact Us\n2591 Dallas Pkwy, Frisco, TX 75034", "", "Boise", "ID"),
      Placed("Location: Jesuit High School Tampa, FL", "", "", "FL"),
      Placed("Location: Jesuit High School Tampa, FL\n4701 N Himes Ave, Tampa, FL 33614", "4701 N Himes Ave", "Tampa", "FL"),
      Placed("LOCATION\nCollege Park, MD", "", "College Park", "MD"),
      Placed("January 16, 2027 Smith Stadium 123 Main St, Boise, ID 83725", "123 Main St", "Boise", "ID"),
      Placed("Grades 9-12 Smith Stadium 123 Main St, Boise, ID 83725", "123 Main St", "Boise", "ID"),
      Placed("Location: 100 W 5th St, Boise, ID 83725", "100 W 5th St", "Boise", "ID"),
      Placed("Location: 200 Highway 12 North, Boise, ID 83725", "200 Highway 12 North", "Boise", "ID"),
      Placed("Mail checks to:\n100 Main St, Frisco, TX 75034", "", "", ""),
      Placed("Location: Ernie Shore Field - Winston-Salem, NC", "", "Winston-Salem", "NC"),
      Placed("LOCATION\nAllendale, MI\nLocation: Big Dome | 12 Lake Rd, Grand Rapids, MI 49503", "12 Lake Rd", "Grand Rapids", "MI"),
      Placed("January 16, 2027 at 1800 Perimeter Rd, Tampa, FL 33620", "1800 Perimeter Rd", "Tampa", "FL"),
      Placed("January 16, 2027 9:00 AM - 12:00 PM 1800 Perimeter Rd, Tampa, FL 33620", "1800 Perimeter Rd", "Tampa", "FL"),
      Placed("Jan 16 9 AM - 12 PM 1800 Perimeter Rd, Tampa, FL 33620", "1800 Perimeter Rd", "Tampa", "FL")
    ]
    for page in pages {
      let data = parse("Winter Camp\n\(page.source)").data
      XCTAssertEqual([data.address, data.city, data.state], page.place, page.source)
    }
  }

  // MARK: Cost, place, type

  func test_cost_isFilledInOnlyWhenThePageGivesOne() throws {
    let expected = [
      "ryzer-single-price": "180", "ryzer-optional-add-on": "330", "ryzer-refund-date": "218.76", "ryzer-plain": "105",
      "ryzer-no-fee-breakdown": "330", "ryzer-dates-disagree": "111",
      "ryzer-three-prices": "", "ryzer-no-event-date-label": "", "ryzer-date-range": "", "ryzer-series": "",
      "showcase-hotel-dates": "", "showcase-labeled": "", "list-nine-camps": "", "list-two-camps": ""
    ]
    for (fixture, cost) in expected {
      XCTAssertEqual(try parse(fixture: fixture).data.cost, cost, fixture)
    }
  }

  func test_cost_overAThousand_canBeSaved() {
    XCTAssertEqual(parse("Winter Camp\nCost: $1,250").data.cost, "1250")
  }

  func test_place_comesFromAStreetAddressOrTheLocationLabel() throws {
    let expected = [
      Placed("ryzer-optional-add-on", "197 S Marion St", "Columbia", "SC"),
      Placed("ryzer-plain", "200 Bloomfield Ave", "West Hartford", "CT"),
      Placed("ryzer-date-range", "456 N Reino Rd", "Newbury Park", "CA"),
      Placed("ryzer-no-event-date-label", "2800 Martin Luther King Jr. Blvd.", "Eugene", "OR"),
      Placed("showcase-labeled", "8601 Scholar Lane", "Las Vegas", "NV"),
      Placed("ryzer-refund-date", "", "Ann Arbor", "MI"),
      Placed("ryzer-series", "", "Allendale", "MI"),
      Placed("showcase-hotel-dates", "", "", "")
    ]
    for page in expected {
      let data = try parse(fixture: page.source).data
      XCTAssertEqual([data.address, data.city, data.state], page.place, page.source)
    }
  }

  func test_type_comesFromTheName_unlessItSaysBoth() throws {
    XCTAssertEqual(try parse(fixture: "ryzer-three-prices").data.type, .camp)
    XCTAssertEqual(try parse(fixture: "showcase-hotel-dates").data.type, .showcase)
    XCTAssertNil(try parse(fixture: "ryzer-single-price").data.type)
    XCTAssertNil(try parse(fixture: "ryzer-plain").data.type)
    XCTAssertNil(try parse(fixture: "list-two-camps").data.type)
  }

  func test_linkAndSource_areAlwaysFilledIn() throws {
    let draft = try parse(fixture: "list-two-camps")
    XCTAssertTrue(draft.data.url.hasPrefix("https://register.example.com/camp"))
    XCTAssertEqual(draft.data.eventSource, .webSearch)
    XCTAssertFalse(draft.data.registered)
  }

  // MARK: Names

  func test_titleTheUserTyped_winsOverThePage() {
    let page = SharedPage(title: "View Winter Camp Details", headings: ["Winter Camp"], text: "Winter Camp")
    let draft = SharedPageParser.draft(page: page, title: "Oregon camp", url: nil, sharedAt: day("2026-12-22"))
    XCTAssertEqual(draft.data.name, "Oregon camp")
  }

  func test_genericHeading_isNotUsedAsTheName() {
    XCTAssertEqual(parse("Upcoming Clinics\nJanuary 24, 2027", headings: ["Upcoming Clinics"]).data.name, "")
  }

  func test_linkWithoutAPage_usesItsTitleAndHasNoDate() {
    let draft = SharedPageParser.draft(
      page: nil, title: "Winter Prospect Camp", url: URL(string: "https://example.com"), sharedAt: day("2026-12-22"))
    XCTAssertEqual(draft.data.name, "Winter Prospect Camp")
    XCTAssertEqual(draft.data.type, .camp)
    XCTAssertNil(draft.data.startDate)
    XCTAssertEqual(draft.dateChoices, [])
  }

  func test_emptyPage_hasNoDateRatherThanToday() {
    XCTAssertNil(parse("").data.startDate)
  }
}
