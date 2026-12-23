//
//  NcaaDatabase.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-11
//  NCAA Division database for auto-filling division and conference
//

import Foundation
import OSLog

nonisolated private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "NcaaDatabase"
)

/// Protocol for NCAA database lookups (enables testing)
protocol NcaaDatabaseManaging: Sendable {
  /// A school's division and conference, or nil when unsure: a blank field gets filled in, a wrong one gets
  /// believed (#930). `collegeId` is the federal college ID that comes with every search result.
  func lookup(schoolName: String, collegeId: String?) async -> NcaaLookupResult?
  /// Correctly spelled NCAA school names close to a misspelled query, best match first.
  func suggestNames(for query: String) async -> [String]
}

extension NcaaDatabaseManaging {
  func suggestNames(for query: String) async -> [String] { [] }
}

/// D1, D2 and D3 schools from the bundled JSON, matched by college ID or by exact name. Same rules as web's
/// `useNcaaLookup`.
actor NcaaDatabase: NcaaDatabaseManaging {
  static let shared = NcaaDatabase(
    d1Schools: loadSchools(from: "ncaa_d1"),
    d2Schools: loadSchools(from: "ncaa_d2"),
    d3Schools: loadSchools(from: "ncaa_d3")
  )

  private struct Entry {
    let division: Division
    let school: NcaaSchoolInfo
  }

  private let schoolNames: [String]
  private let entriesByCollegeId: [String: [Entry]]
  private let entriesByName: [String: [Entry]]

  init(d1Schools: [NcaaSchoolInfo], d2Schools: [NcaaSchoolInfo], d3Schools: [NcaaSchoolInfo]) {
    let entries = d1Schools.map { Entry(division: .d1, school: $0) }
      + d2Schools.map { Entry(division: .d2, school: $0) }
      + d3Schools.map { Entry(division: .d3, school: $0) }

    var byCollegeId: [String: [Entry]] = [:]
    var byName: [String: [Entry]] = [:]
    for entry in entries {
      byName[Self.nameKey(entry.school.name), default: []].append(entry)
      for collegeId in entry.school.unitIds ?? [] {
        byCollegeId[collegeId, default: []].append(entry)
      }
    }

    schoolNames = entries.map(\.school.name)
    entriesByCollegeId = byCollegeId
    entriesByName = byName
  }

  // MARK: - Public API

  func lookup(schoolName: String, collegeId: String?) async -> NcaaLookupResult? {
    if let collegeId, let matches = entriesByCollegeId[collegeId] {
      return Self.agreedResult(matches)
    }

    let matches = entriesByName[Self.nameKey(schoolName)] ?? []
    // An ID we don't have means a different school with the same name (Union College is in New York and
    // Kentucky), unless the listed school has no ID to compare.
    return Self.agreedResult(collegeId == nil ? matches : matches.filter { $0.school.unitIds == nil })
  }

  func suggestNames(for query: String) async -> [String] {
    SchoolNameSuggester.suggestions(for: query, from: schoolNames)
  }

  // MARK: - Private Helpers

  /// Only what every entry agrees on: a merged university can field teams in two conferences.
  private static func agreedResult(_ entries: [Entry]) -> NcaaLookupResult? {
    guard let first = entries.first, entries.allSatisfy({ $0.division == first.division }) else { return nil }
    let isSameConference = entries.allSatisfy { $0.school.conference == first.school.conference }
    return NcaaLookupResult(
      division: first.division,
      conference: isSameConference ? first.school.conference ?? "" : "",
      logo: entries.count == 1 ? first.school.logo : nil
    )
  }

  /// Ignores case, punctuation, "the" and a "-Main Campus" ending; every other word counts.
  nonisolated private static func nameKey(_ name: String) -> String {
    name.lowercased()
      .replacingOccurrences(of: "&", with: " and ")
      .replacingOccurrences(of: #"[-\s]+main\s+campus\s*$"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #"['’.]"#, with: "", options: .regularExpression)
      .components(separatedBy: CharacterSet.alphanumerics.inverted)
      .filter { !$0.isEmpty && $0 != "the" }
      .joined(separator: " ")
  }

  /// Load schools from bundled JSON resource.
  /// Searches bundle root first, then `Resources/` subdirectory to handle
  /// different Xcode bundling behaviors (PBXFileSystemSynchronizedRootGroup
  /// may place files at the root or inside a subdirectory).
  nonisolated static func loadSchools(from filename: String) -> [NcaaSchoolInfo] {
    let url = Bundle.main.url(forResource: filename, withExtension: "json")
      ?? Bundle.main.url(forResource: filename, withExtension: "json", subdirectory: "Resources")

    guard let url else {
      logger.error("NCAA database file not found anywhere in bundle: \(filename).json — division/conference auto-fill will not work")
      return []
    }

    do {
      let data = try Data(contentsOf: url)
      let schools = try JSONDecoder().decode([NcaaSchoolInfo].self, from: data)
      logger.debug("Loaded \(schools.count) schools from \(filename).json at \(url.path)")
      return schools
    } catch {
      logger.error("Failed to decode NCAA database \(filename).json: \(error.localizedDescription)")
      return []
    }
  }
}
