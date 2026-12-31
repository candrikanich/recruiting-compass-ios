import Foundation

/// Whether a college will be at an event. Only `confirmed` means the family was told so.
enum SchoolAttendance: String, CaseIterable, Identifiable, Sendable {
  case confirmed, expected, unknown

  var id: String { rawValue }

  var label: String {
    switch self {
    case .confirmed: String(localized: "Confirmed")
    case .expected: String(localized: "Expected, not confirmed")
    case .unknown: String(localized: "Not sure yet")
    }
  }
}

enum SchoolPriority: String, CaseIterable, Identifiable, Sendable {
  case contact, maybe, skip

  var id: String { rawValue }

  var label: String {
    switch self {
    case .contact: String(localized: "Contact")
    case .maybe: String(localized: "Maybe")
    case .skip: String(localized: "Skip")
    }
  }
}

/// One college on an event's list: a saved school, or a name typed in. Mirrors web `domain/events/attendingSchools.ts`.
struct EventSchool: Decodable, Identifiable, Equatable, Sendable {
  struct Saved: Decodable, Equatable, Sendable {
    let id: String
    let name: String
  }

  let id: String
  let schoolId: String?
  let schoolName: String?
  let school: Saved?
  let attendance: SchoolAttendance
  let source: String?
  let checkedOn: String?
  let priority: SchoolPriority?

  var name: String { school?.name ?? schoolName ?? "" }

  var summary: String {
    let status = attendance == .unknown ? String(localized: "Not sure if they'll be there") : attendance.label
    let checked = checkedOn.map { String(localized: "Checked \(DateFormatting.isoDateString($0))") }
    return [status, source, checked].compactMap(\.self).joined(separator: " \u{00B7} ")
  }

  enum CodingKeys: String, CodingKey {
    case id, school, attendance, priority
    case schoolId = "school_id"
    case schoolName = "school_name"
    case source = "attendance_source"
    case checkedOn = "attendance_checked_on"
  }
}

extension EventSchool {
  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    id = try values.decode(String.self, forKey: .id)
    schoolId = try values.decodeIfPresent(String.self, forKey: .schoolId)
    schoolName = try values.decodeIfPresent(String.self, forKey: .schoolName)
    school = try values.decodeIfPresent(Saved.self, forKey: .school)
    // A value from a newer version must never read as a claim that the school will be there.
    attendance = SchoolAttendance(rawValue: try values.decode(String.self, forKey: .attendance)) ?? .unknown
    source = try values.decodeIfPresent(String.self, forKey: .source)
    checkedOn = try values.decodeIfPresent(String.self, forKey: .checkedOn)
    priority = try values.decodeIfPresent(String.self, forKey: .priority).flatMap(SchoolPriority.init)
  }
}

/// A school on the family's own list.
struct SavedSchool: Decodable, Identifiable, Equatable, Sendable {
  let id: String
  let name: String
  let website: String?
}

/// `schoolId` is nil for a name that isn't on the family's school list.
struct SchoolChoice: Equatable, Sendable {
  let schoolId: String?
  let name: String
}

struct AttendanceDraft: Equatable, Sendable {
  static let sourceMax = 200

  var attendance = SchoolAttendance.unknown
  var source = ""
  var checkedOn: Date?

  init(checkedOn: Date?) { self.checkedOn = checkedOn }

  init(_ row: EventSchool) {
    attendance = row.attendance
    source = row.source ?? ""
    checkedOn = row.checkedOn.flatMap(DateFormatting.parseDateOnly)
  }
}

enum EventSchools {
  static let nameMax = 200

  /// Visits and games are with one school, so they have no list to build.
  static func hasList(forEventType type: String) -> Bool { ["showcase", "camp", "tournament"].contains(type) }

  static func tidied(_ name: String) -> String {
    name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }

  /// Schools the family already tracks lead; each group goes by name.
  static func sorted(_ rows: [EventSchool]) -> [EventSchool] {
    rows.sorted { first, second in
      let isFirstSaved = first.schoolId != nil
      guard isFirstSaved == (second.schoolId != nil) else { return isFirstSaved }
      return first.name.localizedStandardCompare(second.name) == .orderedAscending
    }
  }

  static func isSameName(_ first: String, _ second: String) -> Bool {
    let key = NcaaDatabase.nameKey(first)
    return !key.isEmpty && key == NcaaDatabase.nameKey(second)
  }

  static func isListed(_ school: SchoolChoice, in rows: [EventSchool]) -> Bool {
    rows.contains { row in
      if let listed = row.schoolId, let chosen = school.schoolId { return listed == chosen }
      return isSameName(row.name, school.name)
    }
  }

  static func host(of website: String?) -> String? {
    guard let website, !website.isEmpty else { return nil }
    let url = URL(string: website.contains("://") ? website : "https://\(website)")
    return url?.host()?.lowercased().replacing(/^www\./, with: "")
  }
}
