import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "WorthItViewModel")

/// One event's "Is it worth it?" answers. Everyone in the family shares them. Mirrors web `useWorthItAnswers.ts`.
@Observable
@MainActor
final class WorthItViewModel {
  nonisolated deinit {}

  enum LoadState { case loading, ready, failed }

  private(set) var state = LoadState.loading
  private(set) var saved: WorthItAnswers = [:]
  private(set) var typed: WorthItAnswers = [:]
  private(set) var isSaving = false
  private(set) var didFail = false
  /// Questions a relative answered while these were being typed.
  private(set) var conflicts: [WorthItQuestion] = []
  /// An alert, because the notes in the form can be scrolled out of sight and saving again replaces a relative's answer.
  var isShowingProblem = false
  let writeGate = WriteGate()

  private static let saveAttempts = 3
  private let event: FullEvent
  private let service: any WorthItManaging

  init(event: FullEvent, service: any WorthItManaging) {
    self.event = event
    self.service = service
  }

  var isChanged: Bool { !WorthIt.changes(from: saved, to: typed).isEmpty }

  var problemTitle: String {
    conflicts.isEmpty ? String(localized: "Couldn't save your answers") : String(localized: "Your answers aren't saved yet")
  }

  var problemMessage: String {
    guard !conflicts.isEmpty else {
      return String(localized: "What you typed is still here, so try again.")
    }
    let questions = conflicts.map(\.question).joined(separator: "\n")
    return String(
      localized: "Someone in your family just changed their answer to:\n\(questions)\nLook at theirs first. Saving again uses yours.")
  }

  func type(_ answer: String, for question: WorthItQuestion) {
    typed[question] = WorthIt.clamped(answer)
  }

  func useTheirs(_ question: WorthItQuestion) {
    typed[question] = saved[question]
    conflicts.removeAll { $0 == question }
  }

  /// Does nothing once loaded, so coming back to the sheet never drops what was typed.
  func load() async {
    guard state != .ready else { return }
    state = .loading
    do {
      saved = WorthIt.answers(in: try await fetch().answers)
      typed = saved
      state = .ready
    } catch {
      logger.error("Loading an event's answers failed: \(error.localizedDescription)")
      state = .failed
    }
  }

  /// True once everything typed is saved. What was typed stays either way. If a relative answered the same question
  /// first, theirs is shown and nothing is saved; saving again over that one replaces it on purpose.
  func save() async -> Bool {
    guard state == .ready, !isSaving, isChanged else { return false }
    isSaving = true
    defer { isSaving = false }
    didFail = false
    conflicts = []
    guard await !writeGate.blocksWrite() else { return false }

    let loaded = saved
    let changes = WorthIt.changes(from: loaded, to: typed)
    do {
      for _ in 0..<Self.saveAttempts {
        let latest = try await fetch()
        let answers = WorthIt.answers(in: latest.answers)
        let clashing = WorthIt.conflicts(loaded: loaded, latest: answers, changes: changes)
        guard clashing.isEmpty else {
          saved = answers
          typed = answers.merging(changes) { _, ours in ours }
          conflicts = clashing
          isShowingProblem = true
          return false
        }
        let column = try await service.save(
          WorthIt.merged(changes, into: latest.answers), over: latest.updatedAt, eventId: event.id,
          familyUnitId: try familyId())
        guard let column else { continue }
        saved = WorthIt.answers(in: column.answers)
        typed = saved
        return true
      }
      throw NothingChangedError()
    } catch {
      logger.error("Saving an event's answers failed: \(error.localizedDescription)")
      if await writeGate.explanation(for: error) != nil {
        writeGate.isShowingNotice = true
      } else {
        didFail = true
        isShowingProblem = true
      }
      return false
    }
  }

  private func fetch() async throws -> WorthItColumn {
    try await service.fetch(eventId: event.id, familyUnitId: try familyId())
  }

  /// The event's own family, which stays right after a parent switches athlete.
  private func familyId() throws -> String { try FamilyUnitID.require(event.familyUnitId) }
}
