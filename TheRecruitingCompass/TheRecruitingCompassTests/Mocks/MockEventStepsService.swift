import Foundation
@testable import TheRecruitingCompass

/// A small `event_step_progress` table: one row per event and step.
final class MockEventStepsService: EventStepsManaging, @unchecked Sendable {
  var saved: [String: [EventStepRecord]] = [:]
  var fetchError: Error?
  /// Thrown by add and remove. With `writeLandsAnyway`, the row changes first, as when only the reply is lost.
  var writeError: Error?
  var writeLandsAnyway = false
  /// Fails the read that follows a write, not the first load.
  var readBackError: Error?
  var fetchGate: AsyncGate?
  private(set) var writes: [String] = []
  private(set) var familyIds: [String] = []

  func fetchProgress(eventId: String, familyUnitId: String) async throws -> [EventStepRecord] {
    familyIds.append(familyUnitId)
    let answer = saved[eventId] ?? []
    await fetchGate?.wait()
    if let fetchError { throw fetchError }
    if !writes.isEmpty, let readBackError { throw readBackError }
    return answer
  }

  func fetchProgress(familyUnitId: String) async throws -> [String: [EventStepRecord]] {
    familyIds.append(familyUnitId)
    if let fetchError { throw fetchError }
    return saved
  }

  func add(_ record: EventStepRecord, eventId: String, familyUnitId: String) async throws {
    try write("add \(record.stepKey) \(record.status.rawValue) \(record.dueOn) \(familyUnitId)") {
      saved[eventId, default: []].append(record)
    }
  }

  func remove(stepKey: String, eventId: String, familyUnitId: String) async throws {
    try write("remove \(stepKey) \(familyUnitId)") { saved[eventId]?.removeAll { $0.stepKey == stepKey } }
  }

  private func write(_ call: String, apply: () -> Void) throws {
    writes.append(call)
    if writeError == nil || writeLandsAnyway { apply() }
    if let writeError { throw writeError }
  }
}

extension MockEventStepsService {
  /// For Calendar tests about something else: the steps never finish loading, so none show.
  static var idle: MockEventStepsService {
    let service = MockEventStepsService()
    service.fetchError = CancellationError()
    return service
  }
}

extension FamilyManager {
  /// A signed-in athlete looking at their own family.
  @MainActor
  static func athleteFixture(auth: MockAuthManager? = nil) -> FamilyManager {
    let manager = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth ?? MockAuthManager())
    manager.currentMember = manager.familyMembers.first(where: \.isAthlete)
    return manager
  }
}
