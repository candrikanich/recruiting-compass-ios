import XCTest
@testable import TheRecruitingCompass

final class ContactWindowTests: XCTestCase {
  private func rule(_ sport: String, _ div: String, _ kind: String,
                    ref: String? = nil, date: String? = nil, gender: String? = nil,
                    checked: Bool = true) -> ContactWindowRule {
    ContactWindowRule(sport: sport, division: div, ruleKind: kind,
                      reference: ref, windowDate: date, notes: nil, gender: gender,
                      sourceUrl: checked ? "https://example.com/rule.pdf" : nil,
                      lastVerifiedOn: checked ? "2026-12-30" : nil)
  }
  private func cal(_ y: Int, _ m: Int, _ d: Int) -> Date {
    Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: m, day: d))!
  }

  func test_computeOpenDate_dateAfterGrade() {
    let r = rule("football", "D1", "date_after_grade", ref: "sophomore", date: "Sept 1")
    XCTAssertEqual(ContactWindow.computeWindowOpenDate(r, gradYear: 2027), cal(2025, 9, 1))
  }

  func test_computeOpenDate_dateBeforeGrade() {
    let r = rule("baseball", "D1", "date_before_grade", ref: "junior", date: "Aug 1")
    XCTAssertEqual(ContactWindow.computeWindowOpenDate(r, gradYear: 2027), cal(2025, 8, 1))
  }

  func test_computeOpenDate_unrestrictedOrUnparseable_nil() {
    XCTAssertNil(ContactWindow.computeWindowOpenDate(rule("*", "D3", "unrestricted"), gradYear: 2027))
    XCTAssertNil(ContactWindow.computeWindowOpenDate(
      rule("*", "D1", "date_after_grade", ref: "bogus", date: "Sept 1"), gradYear: 2027))
    XCTAssertNil(ContactWindow.computeWindowOpenDate(
      rule("*", "D1", "date_after_grade", ref: "junior", date: "notadate"), gradYear: 2027))
  }

  func test_evaluate_missingDivisionOrGradYear_failsOpen() {
    let rules = [rule("*", "D1", "date_after_grade", ref: "sophomore", date: "Jun 15")]
    XCTAssertEqual(ContactWindow.evaluate(rules: rules,
      input: .init(sport: "baseball", division: nil, gradYear: 2027, today: cal(2024, 1, 1))).state, .open)
    XCTAssertEqual(ContactWindow.evaluate(rules: rules,
      input: .init(sport: "baseball", division: "D1", gradYear: nil, today: cal(2024, 1, 1))).state, .open)
  }

  func test_evaluate_prefersExactSportOverWildcard() {
    let rules = [
      rule("*", "D1", "date_after_grade", ref: "sophomore", date: "Jun 15"),
      rule("baseball", "D1", "date_before_grade", ref: "junior", date: "Aug 1")
    ]
    let res = ContactWindow.evaluate(rules: rules,
      input: .init(sport: "Baseball", division: "D1", gradYear: 2027, today: cal(2024, 1, 1)))
    XCTAssertEqual(res.rule?.ruleKind, "date_before_grade")
    XCTAssertEqual(res.state, .pre)
  }

  func test_evaluate_afterOpenDate_isOpen() {
    let rules = [rule("baseball", "D1", "date_before_grade", ref: "junior", date: "Aug 1")]
    let res = ContactWindow.evaluate(rules: rules,
      input: .init(sport: "baseball", division: "D1", gradYear: 2027, today: cal(2026, 1, 1)))
    XCTAssertEqual(res.state, .open)
  }

  func test_evaluate_noMatchingRule_failsOpen() {
    let res = ContactWindow.evaluate(rules: [rule("*", "D2", "unrestricted")],
      input: .init(sport: "baseball", division: "D1", gradYear: 2027, today: cal(2024, 1, 1)))
    XCTAssertEqual(res.state, .open)
    XCTAssertNil(res.rule)
  }

  // MARK: - Division I sports with their own date

  private var ownDates: [ContactWindowRule] {
    [
      rule("basketball", "D1", "date_after_grade", checked: false),
      rule("ice hockey", "D1", "date_after_grade", checked: false),
      rule("*", "D1", "date_after_grade", ref: "sophomore", date: "Jun 15"),
      rule("softball", "D1", "date_before_grade", ref: "junior", date: "Sept 1"),
      rule("basketball", "D1", "date_after_grade", ref: "sophomore", date: "Jun 1", gender: "female"),
      rule("basketball", "D1", "date_after_grade", ref: "sophomore", date: "Jun 15", gender: "male"),
      rule("lacrosse", "D1", "date_before_grade", ref: "junior", date: "Sept 1", gender: "female"),
      rule("lacrosse", "D1", "date_before_grade", ref: "junior", date: "Wednesday after Labor Day", gender: "male"),
      rule("ice hockey", "D1", "date_in_spring_of_grade", ref: "sophomore", date: "Jan 1", gender: "male"),
      rule("ice hockey", "D1", "date_before_grade", ref: "junior", date: "Tuesday after Labor Day", gender: "female"),
      rule("wrestling", "D1", "date_in_spring_of_grade", ref: "junior", date: "Apr 1", gender: "male")
    ]
  }

  private func evaluate(_ sport: String, _ gender: String?, _ today: Date) -> ContactWindowResult {
    ContactWindow.evaluate(rules: ownDates, input: .init(
      sport: sport, division: "D1", gender: gender, gradYear: 2029, today: today))
  }

  /// Class of 2029: sophomore year is 2026-27, junior year is 2027-28.
  func test_evaluate_eachSportOpensOnItsOwnDate() throws {
    let cases = [
      ("Softball", "female", cal(2027, 9, 1)),
      ("Basketball", "female", cal(2027, 6, 1)),
      ("Basketball", "male", cal(2027, 6, 15)),
      ("Lacrosse", "female", cal(2027, 9, 1)),
      ("Lacrosse", "male", cal(2027, 9, 8)),
      ("Ice Hockey", "male", cal(2027, 1, 1)),
      ("Ice Hockey", "female", cal(2027, 9, 7)),
      ("Wrestling", "male", cal(2028, 4, 1))
    ]
    for (sport, gender, opensOn) in cases {
      let dayBefore = try XCTUnwrap(Calendar(identifier: .gregorian).date(byAdding: .day, value: -1, to: opensOn))
      let before = evaluate(sport, gender, dayBefore)
      XCTAssertEqual(before.opensOn, opensOn, "\(sport) \(gender)")
      XCTAssertEqual(before.status, .before, "\(sport) \(gender)")
      XCTAssertEqual(evaluate(sport, gender, opensOn).status, .open, "\(sport) \(gender)")
    }
  }

  func test_evaluate_uncheckedRule_isUnknownAndNeverPicksTheIntro() {
    let undated = [("Basketball", nil), ("Ice Hockey", nil)] as [(String, String?)]
    for (sport, gender) in undated {
      let result = evaluate(sport, gender, cal(2027, 1, 1))
      XCTAssertEqual(result.status, .unknown, sport)
      XCTAssertEqual(result.state, .open, sport)
    }
    let dated = ContactWindow.evaluate(
      rules: [rule("baseball", "D1", "date_before_grade", ref: "junior", date: "Aug 1", checked: false)],
      input: .init(sport: "baseball", division: "D1", gradYear: 2029, today: cal(2027, 1, 1)))
    XCTAssertEqual(dated.state, .open)
    XCTAssertEqual(dated.status, .unknown)
    XCTAssertNil(dated.opensOn)
  }

  /// Labor Day on Sept 1, 2, 6 and 7.
  func test_computeOpenDate_afterLaborDay() {
    let lacrosse = rule("lacrosse", "D1", "date_before_grade", ref: "junior", date: "Wednesday after Labor Day")
    for (year, day) in [(2025, 3), (2024, 4), (2027, 8), (2026, 9)] {
      XCTAssertEqual(ContactWindow.computeWindowOpenDate(lacrosse, gradYear: year + 2), cal(year, 9, day))
    }
  }
}
