//
//  DuplicateResult.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-11.
//

import Foundation

/// Result of duplicate school detection
struct DuplicateResult: Sendable {
  let duplicate: School?
  let matchType: DuplicateMatchType?

  var isDuplicate: Bool {
    duplicate != nil
  }

  /// A name match can't be created anyway: the schools table's unique index on
  /// (family_unit_id, lower(btrim(name))) is the same rule, so the insert would always fail.
  var allowsCreatingAnyway: Bool {
    isDuplicate && matchType != .name
  }
}
