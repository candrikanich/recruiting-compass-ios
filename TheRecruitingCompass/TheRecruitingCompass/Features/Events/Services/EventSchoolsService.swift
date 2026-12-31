import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "EventSchoolsService")

/// The school is on this event's list already.
struct SchoolAlreadyListedError: Error {}

protocol EventSchoolsManaging: Sendable {
  func fetchRows(eventId: String, familyUnitId: String) async throws -> [EventSchool]
  func fetchSavedSchools(familyUnitId: String) async throws -> [SavedSchool]
  func fetchCoaches(familyUnitId: String) async throws -> [Coach]
  func add(_ school: SchoolChoice, _ draft: AttendanceDraft, eventId: String, familyUnitId: String) async throws -> EventSchool
  func saveAttendance(_ draft: AttendanceDraft, rowId: String) async throws -> EventSchool
  func savePriority(_ priority: SchoolPriority?, rowId: String) async throws -> EventSchool
  /// Marks a typed-in school as one to contact, now that it's on the family's school list.
  func saveAsContact(schoolId: String, rowId: String) async throws -> EventSchool
  func remove(rowId: String) async throws
}

/// Unique and access rules live in the database: one row per school and event, and only the family's own rows.
struct EventSchoolsServiceImpl: EventSchoolsManaging {
  private static let columns = """
    id, school_id, school_name, attendance, attendance_source, attendance_checked_on, priority, \
    school:schools(id, name)
    """

  func fetchRows(eventId: String, familyUnitId: String) async throws -> [EventSchool] {
    try await logger.fetch("event schools") {
      try await SupabaseManager.shared.client
        .from("event_schools").select(Self.columns)
        .eq("event_id", value: eventId).eq("family_unit_id", value: familyUnitId)
        .execute().value
    }
  }

  func fetchSavedSchools(familyUnitId: String) async throws -> [SavedSchool] {
    try await logger.fetch("saved schools") {
      try await SupabaseManager.shared.client
        .from("schools").select("id, name, website")
        .eq("family_unit_id", value: familyUnitId).order("name")
        .execute().value
    }
  }

  func fetchCoaches(familyUnitId: String) async throws -> [Coach] {
    try await EventsServiceImpl().fetchCoaches(familyUnitId: familyUnitId)
  }

  func add(
    _ school: SchoolChoice, _ draft: AttendanceDraft, eventId: String, familyUnitId: String
  ) async throws -> EventSchool {
    var row = Self.columns(of: draft)
    row["event_id"] = .string(eventId)
    row["family_unit_id"] = .string(familyUnitId)
    if let schoolId = school.schoolId { row["school_id"] = .string(schoolId) } else { row["school_name"] = .string(school.name) }
    let values = row
    return try await reportingDuplicates {
      try await SupabaseManager.shared.client
        .from("event_schools").insert(values).select(Self.columns).single().execute().value
    }
  }

  func saveAttendance(_ draft: AttendanceDraft, rowId: String) async throws -> EventSchool {
    try await update(Self.columns(of: draft), rowId: rowId)
  }

  func savePriority(_ priority: SchoolPriority?, rowId: String) async throws -> EventSchool {
    try await update(["priority": priority.map { .string($0.rawValue) } ?? .null], rowId: rowId)
  }

  func saveAsContact(schoolId: String, rowId: String) async throws -> EventSchool {
    try await update(
      ["priority": .string(SchoolPriority.contact.rawValue), "school_id": .string(schoolId), "school_name": .null],
      rowId: rowId)
  }

  func remove(rowId: String) async throws {
    try await SupabaseManager.shared.client
      .from("event_schools").delete().eq("id", value: rowId).executeChangingRows()
  }

  private func update(_ values: [String: AnyJSON], rowId: String) async throws -> EventSchool {
    let rows: [EventSchool] = try await reportingDuplicates {
      try await SupabaseManager.shared.client
        .from("event_schools").update(values).eq("id", value: rowId).select(Self.columns).execute().value
    }
    guard let row = rows.first else { throw NothingChangedError() }
    return row
  }

  private func reportingDuplicates<T>(_ write: () async throws -> T) async throws -> T {
    do {
      return try await write()
    } catch let error as PostgrestError where error.code == "23505" {
      throw SchoolAlreadyListedError()
    }
  }

  private static func columns(of draft: AttendanceDraft) -> [String: AnyJSON] {
    let source = draft.source.trimmingCharacters(in: .whitespacesAndNewlines)
    return [
      "attendance": .string(draft.attendance.rawValue),
      "attendance_source": source.isEmpty ? .null : .string(source),
      "attendance_checked_on": draft.checkedOn.map { .string(DateFormatting.dateOnlyString(from: $0)) } ?? .null
    ]
  }
}
