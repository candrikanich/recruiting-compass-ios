import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "EventSchoolsViewModel")

/// The colleges a family lists for one event. Everyone in the family shares them. Mirrors web `useEventSchools.ts`.
@Observable
@MainActor
final class EventSchoolsViewModel {
  nonisolated deinit {}

  enum LoadState { case loading, ready, failed }

  let event: FullEvent
  private(set) var state = LoadState.loading
  private(set) var rows: [EventSchool] = []
  private(set) var savedSchools: [SavedSchool] = []
  private(set) var isSaving = false
  private(set) var coachesState = LoadState.loading
  private(set) var coaches: [Coach] = []
  /// Shown as an alert by whichever screen is in front.
  var problem: String?

  private let service: any EventSchoolsManaging
  private let schoolsService: any SchoolsManaging
  private let ncaaDatabase: any NcaaDatabaseManaging
  let userId: String?
  private let today: () -> String
  /// Goes up with every load and save, so a slow older answer never replaces a newer one.
  private var generation = 0

  init(
    event: FullEvent, service: any EventSchoolsManaging, schoolsService: any SchoolsManaging,
    ncaaDatabase: any NcaaDatabaseManaging, userId: String?, today: @escaping () -> String = { LocalDateString.today() }
  ) {
    self.event = event
    self.service = service
    self.schoolsService = schoolsService
    self.ncaaDatabase = ncaaDatabase
    self.userId = userId
    self.today = today
  }

  // MARK: - Loading

  func load() async {
    generation += 1
    let current = generation
    if state == .failed { state = .loading }
    do {
      let familyId = try familyId()
      async let listed = service.fetchRows(eventId: event.id, familyUnitId: familyId)
      async let saved = service.fetchSavedSchools(familyUnitId: familyId)
      let (newRows, newSaved) = try await (listed, saved)
      guard current == generation else { return }
      rows = EventSchools.sorted(newRows)
      savedSchools = newSaved
      state = .ready
    } catch {
      guard current == generation, !Self.isCancellation(error) else { return }
      logger.error("Loading an event's schools failed: \(error.localizedDescription)")
      if state == .ready {
        problem = String(localized: "Couldn't refresh the schools. Check your connection and try again.")
      } else {
        state = .failed
      }
    }
  }

  // MARK: - Writing to coaches

  /// From the first day on, "I'll be at" is no longer true.
  var hasStarted: Bool { event.startDate.prefix(10) <= today() }
  var hasSchoolToContact: Bool { rows.contains(where: isToContact) }

  func isToContact(_ row: EventSchool) -> Bool { row.priority == .contact && row.schoolId != nil }

  func coaches(at row: EventSchool) -> [Coach] { coaches.filter { $0.schoolId == row.schoolId } }

  func message(to coach: Coach, at row: EventSchool) -> QuickCommunicationContext {
    QuickCommunicationContext(
      coach: coach, schoolName: row.name, event: EventMessage(eventId: event.id, purpose: .invite(row.attendance)))
  }

  /// Apart from the schools, so a list that loads is never lost to coaches that don't.
  func loadCoaches() async {
    if coachesState == .failed { coachesState = .loading }
    do {
      coaches = try await service.fetchCoaches(familyUnitId: try familyId())
      coachesState = .ready
    } catch {
      guard !Self.isCancellation(error) else { return }
      logger.error("Loading coaches for an event's schools failed: \(error.localizedDescription)")
      coachesState = .failed
    }
  }

  // MARK: - Changes

  func add(_ school: SchoolChoice, _ draft: AttendanceDraft, gate: WriteGate) async -> Bool {
    let name = EventSchools.tidied(school.name)
    let savedId = school.schoolId ?? savedSchools.first { EventSchools.isSameName($0.name, name) }?.id
    let choice = SchoolChoice(schoolId: savedId, name: name)
    return await change(name, failed: String(localized: "Couldn't add \(name)."), gate: gate) { [service, event] familyId in
      if EventSchools.isListed(choice, in: self.rows) { throw SchoolAlreadyListedError() }
      return try await service.add(choice, draft, eventId: event.id, familyUnitId: familyId)
    }
  }

  func saveAttendance(_ draft: AttendanceDraft, for row: EventSchool, gate: WriteGate) async -> Bool {
    await change(row.name, rowId: row.id, failed: Self.updateFailed(row), gate: gate) { [service] _ in
      try await service.saveAttendance(draft, rowId: row.id)
    }
  }

  /// Choosing to contact a typed-in school saves it to the family's schools, because coaches and messages belong to a
  /// saved one. Nothing else does.
  func setPriority(_ priority: SchoolPriority?, for row: EventSchool, gate: WriteGate) async -> Bool {
    await change(row.name, rowId: row.id, failed: Self.updateFailed(row), gate: gate) { [service] familyId in
      guard priority == .contact, row.schoolId == nil else {
        return try await service.savePriority(priority, rowId: row.id)
      }
      let schoolId = try await self.savedSchoolId(named: row.name, familyId: familyId)
      if self.rows.contains(where: { $0.schoolId == schoolId }) { throw SchoolAlreadyListedError() }
      return try await service.saveAsContact(schoolId: schoolId, rowId: row.id)
    }
  }

  func remove(_ row: EventSchool, gate: WriteGate) async -> Bool {
    await change(row.name, rowId: row.id, failed: String(localized: "Couldn't remove \(row.name)."), gate: gate) { [service] _ in
      do {
        try await service.remove(rowId: row.id)
      } catch is NothingChangedError {
        // Someone else may have removed it first, which is what they wanted.
        self.rows = try await self.latestRows()
        if self.rows.contains(where: { $0.id == row.id }) { throw NothingChangedError() }
      }
      return nil
    }
  }

  // MARK: - Saving

  /// Runs one save and shows its result: the row it returns, or no row once removed.
  private func change(
    _ name: String, rowId: String? = nil, failed: String, gate: WriteGate,
    write: (String) async throws -> EventSchool?
  ) async -> Bool {
    guard !isSaving else { return false }
    isSaving = true
    problem = nil
    defer { isSaving = false }
    guard await !gate.blocksWrite() else { return false }
    do {
      let saved = try await write(try familyId())
      generation += 1
      let others = rows.filter { $0.id != rowId && $0.id != saved?.id }
      rows = EventSchools.sorted(others + [saved].compactMap(\.self))
      return true
    } catch {
      return await report(error, name: name, rowId: rowId, failed: failed, gate: gate)
    }
  }

  private func report(_ error: Error, name: String, rowId: String?, failed: String, gate: WriteGate) async -> Bool {
    logger.error("Changing an event's schools failed: \(error.localizedDescription)")
    if await gate.explanation(for: error) != nil {
      gate.isShowingNotice = true
      return false
    }
    let isStale = error is SchoolAlreadyListedError || error is NothingChangedError
    if isStale, let latest = try? await latestRows() { rows = latest }
    if error is SchoolAlreadyListedError {
      problem = String(localized: "\(name) is already on this event's list.")
    } else if error is NothingChangedError, let rowId, !rows.contains(where: { $0.id == rowId }) {
      problem = String(localized: "Someone in your family already removed \(name).")
    } else {
      problem = String(localized: "\(failed) Check your connection and try again.")
    }
    return false
  }

  private func latestRows() async throws -> [EventSchool] {
    generation += 1
    return EventSchools.sorted(try await service.fetchRows(eventId: event.id, familyUnitId: try familyId()))
  }

  /// Read fresh: someone else in the family may have saved the school since this screen loaded.
  private func savedSchoolId(named name: String, familyId: String) async throws -> String {
    savedSchools = try await service.fetchSavedSchools(familyUnitId: familyId)
    if let match = savedSchools.first(where: { EventSchools.isSameName($0.name, name) }) { return match.id }
    guard let userId else { throw FamilyUnitID.MissingError.missing }
    let ncaa = await ncaaDatabase.lookup(schoolName: name, collegeId: nil)
    let conference = ncaa.flatMap { $0.conference.isEmpty ? nil : $0.conference }
    let school = try await schoolsService.createSchool(request: SchoolCreateRequest(
      userId: userId, familyUnitId: familyId, name: name, location: nil, city: nil, state: nil,
      division: ncaa?.division.rawValue, conference: conference, website: nil, twitterHandle: nil,
      instagramHandle: nil, ncaaId: nil, notes: nil, status: SchoolStatus.researching.rawValue,
      academicInfo: nil, faviconUrl: nil))
    // The Schools list is cached, and would otherwise miss the new school for a while.
    await InMemoryCache.shared.remove(forKey: ListCacheKeys.schools(familyUnitId: familyId))
    savedSchools.append(SavedSchool(id: school.id, name: school.name, website: nil))
    return school.id
  }

  /// The event's own family, which stays right after a parent switches athlete.
  private func familyId() throws -> String { try FamilyUnitID.require(event.familyUnitId) }

  private static func updateFailed(_ row: EventSchool) -> String { String(localized: "Couldn't update \(row.name).") }

  private static func isCancellation(_ error: Error) -> Bool {
    error is CancellationError || (error as? URLError)?.code == .cancelled
  }
}
