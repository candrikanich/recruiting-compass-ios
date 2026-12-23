//
//  NcaaSchoolInfo.swift
//  TheRecruitingCompass
//
//  Created on 2026-02-11
//  Model for NCAA school information from bundled database
//

import Foundation

/// NCAA school information for division/conference lookup
struct NcaaSchoolInfo: Codable, Sendable {
  let name: String
  let conference: String?  // Optional: some entries in the JSON have null conference
  let logo: String?
  /// Federal college IDs (IPEDS UnitID, the College Scorecard `id`). Several for a joint team.
  let unitIds: [String]?

  nonisolated init(name: String, conference: String?, logo: String? = nil, unitIds: [String]? = nil) {
    self.name = name
    self.conference = conference
    self.logo = logo
    self.unitIds = unitIds
  }

  enum CodingKeys: String, CodingKey {
    case name
    case conference
    case logo
    case unitIds
  }
}
