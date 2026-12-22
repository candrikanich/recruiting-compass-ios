import Foundation
import Observation

/// Records Home visits and holds "Since you were away". The card is a bonus: a failure is reported and leaves it out,
/// and never reaches the rest of Home.
@Observable
@MainActor
final class AwaySummaryViewModel {
  nonisolated deinit {}

  private(set) var summary: AwaySummary?
  private(set) var dismissFailed = false

  @ObservationIgnored private var athleteId: String?
  @ObservationIgnored private var recordedAt: Date?
  /// Bumped by every visit, dismissal and athlete change, so a slow answer never overwrites a newer state.
  @ObservationIgnored private var latest = 0

  private static let recheckAfter: TimeInterval = 60 * 60

  private let service: any DashboardVisitManaging
  private let now: @Sendable () -> Date
  private let reportFailure: @MainActor (Error) -> Void

  init(
    service: any DashboardVisitManaging = DashboardVisitService(),
    now: @escaping @Sendable () -> Date = { .now },
    reportFailure: @escaping @MainActor (Error) -> Void = { CrashReporting.reportDashboardFallback(.dashboardVisit, $0) }
  ) {
    self.service = service
    self.now = now
    self.reportFailure = reportFailure
  }

  /// Home appeared for `athleteId`; nil until it is known, or while there is no athlete to show.
  func homeAppeared(athleteId newAthleteId: String?) async {
    if newAthleteId != athleteId {
      // Never show one athlete's activity on another's dashboard, even while the new counts load.
      latest += 1
      summary = nil
      dismissFailed = false
      athleteId = newAthleteId
    }
    await record()
  }

  /// An app left in memory for days never reloads: coming back to it is a visit too.
  func appBecameActive() async {
    guard let recordedAt, now().timeIntervalSince(recordedAt) >= Self.recheckAfter else { return }
    await record()
  }

  private func record() async {
    guard let athleteId else { return }
    recordedAt = now()
    latest += 1
    let request = latest
    do {
      let answer = try await service.recordVisit(
        athleteId: athleteId, today: LocalDateString.today(now: now()))
      if request == latest { summary = answer }
    } catch {
      // A cancelled call is not a failed one: nothing was learned, so the card stays as it was.
      guard !Task.isCancelled, !ViewModelHelpers.isCancellation(error) else { return }
      reportFailure(error)
      // The old counts may be days out of date by now.
      if request == latest {
        summary = nil
        dismissFailed = false
      }
    }
  }

  func dismiss() async {
    let dismissed = summary
    summary = nil
    dismissFailed = false
    latest += 1
    let request = latest
    do {
      try await service.dismissSummary()
    } catch {
      reportFailure(error)
      guard request == latest else { return }
      summary = dismissed
      dismissFailed = true
    }
  }
}
