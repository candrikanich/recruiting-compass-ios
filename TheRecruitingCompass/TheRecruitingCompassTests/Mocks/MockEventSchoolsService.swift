import Foundation
@testable import TheRecruitingCompass

/// A small `event_schools` table for one event, with the database's "one row per school" rule.
final class MockEventSchoolsService: EventSchoolsManaging, @unchecked Sendable {
  var rows: [EventSchool] = []
  var savedSchools: [SavedSchool] = []
  var coaches: [Coach] = []
  var coachesError: Error?
  var fetchError: Error?
  var writeError: Error?
  /// Awaited after reading the rows, so tests can hold a slow load in flight.
  var fetchGate: (@Sendable () async -> Void)?
  private(set) var familyIds: Set<String> = []
  private(set) var writeCount = 0
  /// The screen reads its rows and the saved schools at the same time.
  private let lock = NSLock()

  func fetchRows(eventId: String, familyUnitId: String) async throws -> [EventSchool] {
    record(familyUnitId)
    if let fetchError { throw fetchError }
    let read = rows
    await fetchGate?()
    return read
  }

  func fetchSavedSchools(familyUnitId: String) async throws -> [SavedSchool] {
    record(familyUnitId)
    if let fetchError { throw fetchError }
    return savedSchools
  }

  func fetchCoaches(familyUnitId: String) async throws -> [Coach] {
    record(familyUnitId)
    if let coachesError { throw coachesError }
    return coaches
  }

  func add(
    _ school: SchoolChoice, _ draft: AttendanceDraft, eventId: String, familyUnitId: String
  ) async throws -> EventSchool {
    record(familyUnitId)
    try checkWrite()
    if rows.contains(where: { $0.schoolId != nil && $0.schoolId == school.schoolId }) { throw SchoolAlreadyListedError() }
    let row = EventSchool.fixture(
      id: "row\(rows.count + 1)", schoolId: school.schoolId, name: school.name, attendance: draft.attendance,
      source: draft.source.isEmpty ? nil : draft.source)
    rows.append(row)
    return row
  }

  func saveAttendance(_ draft: AttendanceDraft, rowId: String) async throws -> EventSchool {
    try change(rowId) {
      .fixture(id: $0.id, schoolId: $0.schoolId, name: $0.name, attendance: draft.attendance, source: draft.source, priority: $0.priority)
    }
  }

  func savePriority(_ priority: SchoolPriority?, rowId: String) async throws -> EventSchool {
    try change(rowId) {
      .fixture(id: $0.id, schoolId: $0.schoolId, name: $0.name, attendance: $0.attendance, source: $0.source, priority: priority)
    }
  }

  func saveAsContact(schoolId: String, rowId: String) async throws -> EventSchool {
    try change(rowId) {
      .fixture(id: $0.id, schoolId: schoolId, name: $0.name, attendance: $0.attendance, source: $0.source, priority: .contact)
    }
  }

  func remove(rowId: String) async throws {
    try checkWrite()
    guard rows.contains(where: { $0.id == rowId }) else { throw NothingChangedError() }
    rows.removeAll { $0.id == rowId }
  }

  private func change(_ rowId: String, to changed: (EventSchool) -> EventSchool) throws -> EventSchool {
    try checkWrite()
    guard let index = rows.firstIndex(where: { $0.id == rowId }) else { throw NothingChangedError() }
    rows[index] = changed(rows[index])
    return rows[index]
  }

  private func record(_ familyUnitId: String) {
    lock.withLock { _ = familyIds.insert(familyUnitId) }
  }

  private func checkWrite() throws {
    writeCount += 1
    if let writeError { throw writeError }
  }
}

extension EventSchool {
  static func fixture(
    id: String = "row1", schoolId: String? = nil, name: String, attendance: SchoolAttendance = .unknown,
    source: String? = nil, checkedOn: String? = nil, priority: SchoolPriority? = nil
  ) -> EventSchool {
    EventSchool(
      id: id, schoolId: schoolId, schoolName: schoolId == nil ? name : nil,
      school: schoolId.map { Saved(id: $0, name: name) }, attendance: attendance, source: source, checkedOn: checkedOn,
      priority: priority)
  }
}
