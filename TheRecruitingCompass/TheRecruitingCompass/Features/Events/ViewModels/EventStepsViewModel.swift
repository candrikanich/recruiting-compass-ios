import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "EventStepsViewModel")

/// One camp or showcase's dated steps, and which ones the athlete finished. Mirrors web `useEventSteps.ts`.
@Observable
@MainActor
final class EventStepsViewModel {
  nonisolated deinit {}

  enum LoadState { case loading, ready, failed }

  private(set) var state = LoadState.loading
  private(set) var isSaving = false
  /// The step whose last change didn't save.
  private(set) var failedKey: String?
  private var records: [EventStepRecord] = []

  private let service: any EventStepsManaging
  private let familyManager: FamilyManager
  private let writeGate: WriteGate
  private let today: () -> String
  /// Goes up when a load or save begins and when a save lands, so an older answer never replaces a newer one.
  private var generation = 0

  init(
    service: any EventStepsManaging, familyManager: FamilyManager, writeGate: WriteGate,
    today: @escaping () -> String = { DateFormatting.dateOnlyString(from: .now) }
  ) {
    self.service = service
    self.familyManager = familyManager
    self.writeGate = writeGate
    self.today = today
  }

  /// Only the athlete checks off steps. The server refuses anyone else.
  var canChange: Bool { familyManager.currentMember?.isAthlete == true }
  var isParent: Bool { familyManager.currentMember?.isParent == true }

  func steps(for event: FullEvent) -> [EventStep] {
    event.steps(progress: records, today: today())
  }

  func load(_ event: FullEvent) async {
    guard EventSteps.exist(forEventType: event.type) else { return }
    generation += 1
    let current = generation
    if state == .failed { state = .loading }
    do {
      let saved = try await service.fetchProgress(eventId: event.id, familyUnitId: try familyId(of: event))
      guard current == generation else { return }
      records = saved
      state = .ready
    } catch {
      guard current == generation, !Self.isCancellation(error) else { return }
      logger.error("Loading an event's steps failed: \(error.localizedDescription)")
      // Without what's saved, a finished step would come back as open.
      records = []
      state = .failed
    }
  }

  /// Marks a step done or skipped. True when that is what's saved afterwards.
  func record(_ step: EventStep, as status: EventStepStatus, for event: FullEvent) async -> Bool {
    let wanted = EventStepRecord(stepKey: step.key, status: status, dueOn: step.dueOn)
    return await change(step.key, to: wanted, for: event) { [service] familyId in
      try await service.add(wanted, eventId: event.id, familyUnitId: familyId)
    }
  }

  func undo(_ step: EventStep, for event: FullEvent) async -> Bool {
    await change(step.key, to: nil, for: event) { [service] familyId in
      try await service.remove(stepKey: step.key, eventId: event.id, familyUnitId: familyId)
    }
  }

  // MARK: - Saving

  /// Saves one step, then shows what's really saved. A save can land although its reply was lost, or another device
  /// can save the same thing first; neither is a failure. If the save lands but can't be read back, the save itself
  /// is what's shown.
  private func change(
    _ stepKey: String, to wanted: EventStepRecord?, for event: FullEvent, write: (String) async throws -> Void
  ) async -> Bool {
    guard canChange, !isSaving else { return false }
    isSaving = true
    failedKey = nil
    defer { isSaving = false }
    guard await !writeGate.blocksWrite() else { return false }

    generation += 1
    let familyId: String
    do { familyId = try self.familyId(of: event) } catch { return await reportFailure(error, stepKey) }

    var failure: Error?
    do { try await write(familyId) } catch { failure = error }

    let saved: [EventStepRecord]
    do {
      saved = try await service.fetchProgress(eventId: event.id, familyUnitId: familyId)
    } catch {
      if let failure { return await reportFailure(failure, stepKey) }
      logger.warning("Saved an event step but couldn't read it back: \(error.localizedDescription)")
      saved = records.filter { $0.stepKey != stepKey } + [wanted].compactMap(\.self)
    }
    show(saved)
    guard saved.first(where: { $0.stepKey == stepKey })?.status == wanted?.status else {
      return await reportFailure(failure, stepKey)
    }
    return true
  }

  private func show(_ saved: [EventStepRecord]) {
    generation += 1
    records = saved
    state = .ready
  }

  private func reportFailure(_ error: Error?, _ stepKey: String) async -> Bool {
    logger.error("Saving an event step failed: \(error?.localizedDescription ?? "saved as something else")")
    if let error, await writeGate.explanation(for: error) != nil {
      writeGate.isShowingNotice = true
    } else {
      failedKey = stepKey
    }
    return false
  }

  /// The event's own family, which stays right after a parent switches athlete.
  private func familyId(of event: FullEvent) throws -> String {
    try FamilyUnitID.require(event.familyUnitId)
  }

  private static func isCancellation(_ error: Error) -> Bool {
    error is CancellationError || (error as? URLError)?.code == .cancelled
  }
}
