//
//  AddSchoolViewModel+NcaaLookup.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-11
//  Phase 1: NCAA Database Integration
//

import Foundation
import OSLog

private let ncaaLogger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "AddSchoolViewModel.NcaaLookup"
)

// MARK: - NCAA Database Lookup Extension

extension AddSchoolViewModel {

  /// Looks up a name typed by hand, first dropping what an earlier version of the name filled in: "Boston College"
  /// must not keep a match made on the way there.
  func handleNameChanged(_ newName: String) {
    // Picking a search result sets the name too, and `selectCollege` looks that school up by its ID.
    guard newName != selectedCollege?.name else { return }

    clearNcaaAutoFill()
    Task { await performNcaaLookup(for: newName, collegeId: nil) }
  }

  /// Fills in division and conference when the school is known for certain. Never replaces a division or conference
  /// that is already set.
  func performNcaaLookup(for schoolName: String, collegeId: String?) async {
    guard formState.division == nil,
          let result = await ncaaDatabase.lookup(schoolName: schoolName, collegeId: collegeId) else { return }

    // The name or the division may have changed while the lookup ran.
    guard formState.name == schoolName, formState.division == nil else {
      ncaaLogger.debug("Discarding a stale NCAA result")
      return
    }

    let conference = formState.conference.isEmpty ? result.conference : ""
    formState.division = result.division
    if !conference.isEmpty { formState.conference = conference }
    ncaaAutoFill = NcaaLookupResult(division: result.division, conference: conference)

    let filledIn = [result.division.displayName, conference].filter { !$0.isEmpty }.joined(separator: ", ")
    announcer.announce("Auto-filled: \(filledIn)")
  }

  /// Leaves alone anything the person has changed since.
  private func clearNcaaAutoFill() {
    guard let filled = ncaaAutoFill else { return }
    ncaaAutoFill = nil
    if formState.division == filled.division { formState.division = nil }
    if formState.conference == filled.conference { formState.conference = "" }
  }
}
