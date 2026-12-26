//
//  NcaaDatabaseTests.swift
//  TheRecruitingCompassTests
//

import Testing
@testable import TheRecruitingCompass

/// The real bundled list through the real lookup, on purpose. These tests used to run a copy of the lookup, and
/// missed that hundreds of schools got the wrong division or conference (#930).
@Suite("NcaaDatabase — bundled list")
@MainActor
struct NcaaDatabaseBundledListTests {
  private let database = NcaaDatabase.shared

  private let schools: [(division: Division, info: NcaaSchoolInfo)] =
    NcaaDatabase.loadSchools(from: "ncaa_d1").map { (.d1, $0) }
    + NcaaDatabase.loadSchools(from: "ncaa_d2").map { (.d2, $0) }
    + NcaaDatabase.loadSchools(from: "ncaa_d3").map { (.d3, $0) }

  @Test func theListIsBundled() {
    #expect(schools.count > 1_000)
  }

  @Test func everySchoolGetsItsOwnDivisionAndConferenceByName() async {
    var wrong: [String] = []
    for school in schools {
      let result = await database.lookup(schoolName: school.info.name, collegeId: nil)
      if result?.division != school.division || result?.conference != school.info.conference ?? "" {
        wrong.append(school.info.name)
      }
    }
    #expect(wrong.isEmpty)
  }

  @Test func everySchoolGetsItsOwnDivisionByIdWhateverTheSearchCallsIt() async {
    var wrong: [String] = []
    for school in schools {
      for collegeId in school.info.unitIds ?? [] {
        let result = await database.lookup(schoolName: "A name we don't list", collegeId: collegeId)
        let isConferenceRight = result?.conference.isEmpty == true || result?.conference == school.info.conference
        if result?.division != school.division || !isConferenceRight { wrong.append(school.info.name) }
      }
    }
    #expect(wrong.isEmpty)
  }

  /// A school that moved up shows up here first: its new conference, its old division.
  @Test func eachConferenceIsListedInOneDivisionOnly() {
    let listed = schools.filter { $0.info.conference != nil && $0.info.conference != "Independent" }
    let split = Dictionary(grouping: listed) { $0.info.conference }
      .filter { Set($0.value.map(\.division)).count > 1 }
    #expect(split.isEmpty)
  }

  /// A refreshed list must not quietly lose IDs: those schools would go blank.
  @Test func everySchoolThatHasACollegeIdIsListedWithIt() {
    let missing = schools.map(\.info).filter { ($0.unitIds ?? []).isEmpty }.map(\.name)
    // The first has no website or location to identify it by; the second is Canadian, so it has no federal ID.
    #expect(missing == ["EC University ", "Simon Fraser University"])
  }

  @Test(arguments: [
    ("University of Michigan-Ann Arbor", "170976", Division.d1, "Big Ten Conference"),
    ("Wingate University", "199962", .d2, "South Atlantic Conference"),
    ("Georgia Institute of Technology-Main Campus", "139755", .d1, "Atlantic Coast Conference"),
    ("Boston University", "164988", .d1, "Patriot League"),
    // A merged university whose teams are in two conferences: say only what's certain.
    ("Vermont State University", "231165", .d3, "")
  ])
  func searchResults(name: String, collegeId: String, division: Division, conference: String) async {
    let result = await database.lookup(schoolName: name, collegeId: collegeId)
    #expect(result?.division == division)
    #expect(result?.conference == conference)
  }

  @Test(arguments: [
    ("Ohio University-Lancaster Campus", "204848"), // satellite campus
    ("Wingate University", "999999"), // another school with a listed name
    ("Union College", "157863"), // the Kentucky one, which isn't NCAA
    ("Boston", nil),
    ("Georgia Tech", nil),
    ("Boston Colege", nil),
    ("Forms College", nil),
    ("   ", nil),
    ("", nil)
  ] as [(String, String?)])
  func fillsInNothingWhenUnsure(name: String, collegeId: String?) async {
    #expect(await database.lookup(schoolName: name, collegeId: collegeId) == nil)
  }

  @Test func ignoresCasePunctuationTheAndMainCampus() async {
    let result = await database.lookup(schoolName: "  the BOSTON college-Main Campus ", collegeId: nil)
    #expect(result?.conference == "Atlantic Coast Conference")
  }

  @Test func misspelledSearchesStillGetSuggestions() async {
    #expect(await database.suggestNames(for: "Michgan").contains("University of Michigan"))
  }
}

@Suite("NcaaDatabase — rules")
@MainActor
struct NcaaDatabaseRulesTests {
  @Test func aNameSharedAcrossDivisionsFillsInNothing() async {
    let database = NcaaDatabase(
      d1Schools: [NcaaSchoolInfo(name: "Test University", conference: "One")],
      d2Schools: [NcaaSchoolInfo(name: "Test University", conference: "Two")],
      d3Schools: []
    )
    #expect(await database.lookup(schoolName: "Test University", collegeId: nil) == nil)
  }

  @Test func aListedSchoolWithoutAnIdStillMatchesByName() async {
    let database = NcaaDatabase(
      d1Schools: [], d2Schools: [NcaaSchoolInfo(name: "Test University", conference: nil)], d3Schools: []
    )
    let result = await database.lookup(schoolName: "Test University", collegeId: "1")
    #expect(result?.division == .d2)
    #expect(result?.conference.isEmpty == true)
  }
}
