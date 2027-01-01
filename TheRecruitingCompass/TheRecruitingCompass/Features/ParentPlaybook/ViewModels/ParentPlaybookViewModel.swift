import Foundation
import Observation

/// The Playbook screen: every tip, and the switch for tips on Home. The two load apart, so one failing leaves the
/// other usable.
@Observable
@MainActor
final class ParentPlaybookViewModel {
  nonisolated deinit {}

  enum TipsState: Equatable {
    case loading
    case loaded([ParentTip])
    case failed
  }

  enum SettingFailure: Equatable {
    case load, save
  }

  private(set) var tips = TipsState.loading
  /// Nil until it has loaded: a guess could show "on" to someone who turned it off.
  private(set) var tipsOn: Bool?
  private(set) var settingFailure: SettingFailure?
  private(set) var isSaving = false
  /// Counts saves, so a read can tell one started while it was out, even if that save has finished.
  @ObservationIgnored private var saves = 0

  private let service: any ParentPlaybookManaging
  private let reportFailure: @MainActor (Error) -> Void

  init(
    service: any ParentPlaybookManaging = ParentPlaybookServices.current,
    reportFailure: @escaping @MainActor (Error) -> Void = { CrashReporting.reportDashboardFallback(.parentTip, $0) }
  ) {
    self.service = service
    self.reportFailure = reportFailure
  }

  func load() async {
    async let list: Void = loadTips()
    async let setting: Void = loadSetting()
    _ = await (list, setting)
  }

  /// A server without the list route answers 404, which reads as any other failure: a message and Try again.
  func loadTips() async {
    if case .loaded = tips {} else { tips = .loading }
    do {
      let all = try await service.allTips()
      tips = all.isEmpty ? .failed : .loaded(all)
    } catch {
      guard !Task.isCancelled, !ViewModelHelpers.isCancellation(error) else { return }
      reportFailure(error)
      // A list already on screen is still right.
      if case .loaded = tips { return }
      tips = .failed
    }
  }

  func loadSetting() async {
    guard !isSaving else { return }
    if settingFailure == .load { settingFailure = nil }
    let savesBefore = saves
    do {
      let value = try await service.tipsOn()
      // A save started after this read is newer than its answer.
      guard saves == savesBefore else { return }
      tipsOn = value
      settingFailure = nil
    } catch {
      guard !Task.isCancelled, !ViewModelHelpers.isCancellation(error) else { return }
      reportFailure(error)
      if tipsOn == nil { settingFailure = .load }
    }
  }

  func setTipsOn(_ next: Bool) async {
    guard !isSaving, let previous = tipsOn, previous != next else { return }
    saves += 1
    isSaving = true
    defer { isSaving = false }
    settingFailure = nil
    tipsOn = next
    do {
      try await service.setTipsOn(next)
    } catch {
      reportFailure(error)
      tipsOn = previous
      settingFailure = .save
    }
  }
}
