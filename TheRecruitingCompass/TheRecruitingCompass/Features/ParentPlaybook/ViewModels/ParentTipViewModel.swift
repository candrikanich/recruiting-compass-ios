import Foundation
import Observation
import SwiftUI

/// The tip on a parent's Home. A tip is a bonus: a failure to load leaves the card out and never reaches the rest of
/// Home.
@Observable
@MainActor
final class ParentTipViewModel {
  nonisolated deinit {}

  /// Sent with no properties, as on web: which tip it was would say something about the athlete.
  enum Event: String {
    case shown = "parent_tip_shown"
    case dismissed = "parent_tip_dismissed"
    case linkOpened = "parent_tip_link_opened"
  }

  static var dismissFailedText: String { String(localized: "Couldn't dismiss that tip. Please try again.") }

  private(set) var tip: ParentTip?
  private(set) var dismissFailed = false

  @ObservationIgnored private var athleteId: String?
  /// Advanced when the athlete changes, so a dismissal that fails late can't put their tip on the next one's Home.
  @ObservationIgnored private var athleteGeneration = 0
  /// Advanced by every request and change, so a slow answer never overwrites a newer state.
  @ObservationIgnored private var latest = 0
  /// Still being saved: a reload in the meantime can answer with it again.
  @ObservationIgnored private var dismissing: Set<String> = []
  /// A tip that stays or comes back was not shown again.
  @ObservationIgnored private var countedTipId: String?

  private let service: any ParentPlaybookManaging
  private let now: @Sendable () -> Date
  private let calendar: @Sendable () -> Calendar
  private let reportFailure: @MainActor (Error) -> Void
  private let announce: @MainActor (String) -> Void

  init(
    service: any ParentPlaybookManaging = ParentPlaybookServices.current,
    now: @escaping @Sendable () -> Date = { .now },
    // Asked each time: a calendar kept from launch stays in the time zone Home was first shown in.
    calendar: @escaping @Sendable () -> Calendar = { .current },
    reportFailure: @escaping @MainActor (Error) -> Void = { CrashReporting.reportDashboardFallback(.parentTip, $0) },
    announce: @escaping @MainActor (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
  ) {
    self.service = service
    self.now = now
    self.calendar = calendar
    self.reportFailure = reportFailure
    self.announce = announce
  }

  /// `newAthleteId` is nil for an athlete's account and until a parent has one selected: nothing is asked for.
  func show(athleteId newAthleteId: String?) async {
    if newAthleteId != athleteId {
      // Never leave one athlete's tip up on another's Home.
      athleteGeneration += 1
      latest += 1
      tip = nil
      dismissFailed = false
      athleteId = newAthleteId
    }
    await reload()
  }

  /// Also for coming back to the app: the tip may have been dismissed on web, or the day may have changed.
  func reload() async {
    guard let athleteId else { return }
    latest += 1
    let request = latest
    do {
      let answer = try await service.tip(athleteId: athleteId, today: LocalDateString.today(now: now(), calendar: calendar()))
      guard request == latest else { return }
      put(answer.flatMap { dismissing.contains($0.id) ? nil : $0 })
    } catch {
      // A cancelled call is not a failed one: nothing was learned, so the card stays as it was.
      guard !Task.isCancelled, !ViewModelHelpers.isCancellation(error) else { return }
      reportFailure(error)
      if request == latest { put(nil) }
    }
  }

  func dismiss() async {
    guard let dismissed = tip else { return }
    track(.dismissed)
    tip = nil
    dismissFailed = false
    latest += 1
    let generation = athleteGeneration
    dismissing.insert(dismissed.id)
    defer { dismissing.remove(dismissed.id) }
    do {
      try await service.dismiss(tipId: dismissed.id)
      announce(String(localized: "Tip dismissed"))
    } catch {
      reportFailure(error)
      guard generation == athleteGeneration, tip == nil else { return }
      latest += 1
      tip = dismissed
      dismissFailed = true
      announce(Self.dismissFailedText)
    }
  }

  func linkOpened() {
    track(.linkOpened)
  }

  private func put(_ newTip: ParentTip?) {
    if newTip != tip { dismissFailed = false }
    tip = newTip
    if let newTip, newTip.id != countedTipId {
      countedTipId = newTip.id
      track(.shown)
    }
  }

  private func track(_ event: Event) {
    Analytics.capture(event.rawValue)
  }
}
