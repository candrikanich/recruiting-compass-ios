import Foundation
import Observation
import OSLog
import Sentry

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "NuxProgressManager")

/// Manages NUX (New User Experience) checklist progress. Mutations apply locally first so the UI answers
/// at once, then save to the server one at a time. `confirmed` is the last state the server accepted: a failed
/// save falls back to it (plus any saves still waiting), never over a later success, and analytics fire only
/// after the save they describe succeeded. Mirrors web's `persistProgress`.
///
/// A save belongs to the user and session that requested it. Sign-out or an account switch ends that session:
/// its queued saves are dropped and an in-flight one neither rolls back into nor reports against the new account.
@Observable
@MainActor
final class NuxProgressManager {
  nonisolated deinit {}

  static let shared = NuxProgressManager()

  var progress: NuxProgress = .empty
  var isLoaded = false
  /// The saved progress couldn't be read, so `progress` is only a blank start.
  private(set) var didLoadFail = false

  private struct PendingSave {
    let id = UUID()
    let userId: String
    let session: Int
    let apply: (inout NuxProgress) -> Void
    let onSaved: (() -> Void)?
  }

  private let service: any NuxProgressManaging
  private var currentUserId: String?
  /// Advanced by `reset()`; a fetch or save only applies while its session is still current.
  private var session = 0
  @ObservationIgnored private var inFlightLoad: (userId: String, task: Task<Void, Never>)?
  @ObservationIgnored private var confirmed: NuxProgress = .empty
  @ObservationIgnored private var pending: [PendingSave] = []
  @ObservationIgnored private var saveQueue: Task<Void, Never>?

  private let roleProvider: @MainActor () -> UserRole?
  private let errorReporter: @MainActor (Error) -> Void

  init(
    service: (any NuxProgressManaging)? = nil,
    roleProvider: @escaping @MainActor () -> UserRole? = { AuthManager.shared.user?.role },
    errorReporter: @escaping @MainActor (Error) -> Void = { SentrySDK.capture(error: $0) }
  ) {
    self.service = service ?? NuxProgressServiceImpl(supabaseManager: .shared)
    self.roleProvider = roleProvider
    self.errorReporter = errorReporter
  }

  /// Joins a load already in flight for the same user: the app root and the dashboard both ask at launch.
  func load(userId: String) async {
    if let inFlightLoad, inFlightLoad.userId == userId {
      await inFlightLoad.task.value
      return
    }
    let task = Task { await performLoad(userId: userId) }
    inFlightLoad = (userId, task)
    await task.value
    if inFlightLoad?.task == task { inFlightLoad = nil }
  }

  private func performLoad(userId: String) async {
    if currentUserId != userId { endSession() }
    currentUserId = userId
    let loadSession = session
    do {
      let fetched = try await service.fetchNuxProgress(userId: userId)
      guard loadSession == session, currentUserId == userId else { return }
      confirmed = fetched
      progress = replayPending()
      didLoadFail = false
      isLoaded = true
      logger.info("NUX progress loaded for user \(userId, privacy: .private) (\(self.progress.checklist.completedCount)/\(NuxChecklistKey.allCases.count))")
    } catch {
      guard loadSession == session, currentUserId == userId else { return }
      logger.error("Failed to load NUX progress: \(error.localizedDescription)")
      confirmed = .empty
      progress = replayPending()
      didLoadFail = true
      isLoaded = true
    }
  }

  func completeItem(_ key: NuxChecklistKey) {
    guard !progress.isItemCompleted(key) else { return }
    let now = Date()
    let role = roleProvider()
    mutate({ draft in
      draft.completeItem(key, now: now)
      draft.updateChecklistCompletion(now: now)
    }, onSaved: {
      OnboardingAnalytics.checklistItemCompleted(item: key.rawValue, role: role)
    })
    logger.info("NUX item completed: \(key.rawValue) (\(self.progress.checklist.completedCount)/\(NuxChecklistKey.allCases.count))")
  }

  /// Updates the profile-completion timestamp used by the 24h auto-hide banner.
  /// No-ops (and skips persist) when the mutation doesn't change state.
  func updateProfileCompletion(percentage: Double) {
    let previousCompletedAt = progress.profileCompletion.completedAt
    let now = Date()
    var projected = progress
    projected.updateProfileCompletion(percentage: percentage, now: now)
    guard projected.profileCompletion.completedAt != previousCompletedAt else { return }
    logger.info("NUX profile completion updated (percentage: \(percentage))")
    mutate { $0.updateProfileCompletion(percentage: percentage, now: now) }
  }

  func dismissChecklist() {
    let now = Date()
    mutate({ $0.checklist.dismissedAt = now }, onSaved: { OnboardingAnalytics.checklistDismissed() })
    logger.info("NUX checklist dismissed")
  }

  func resumeChecklist() {
    mutate { $0.checklist.dismissedAt = nil }
    logger.info("NUX checklist resumed")
  }

  func dismissPrompt(_ key: String) {
    let now = Date()
    mutate { $0.dismissPrompt(key, now: now) }
    logger.info("NUX prompt dismissed: \(key)")
  }

  func recordFirstVisit(_ key: String) {
    guard progress.firstVisits[key] == nil else { return }
    let now = Date()
    mutate { $0.firstVisits[key] = now }
    logger.info("NUX first visit recorded: \(key)")
  }

  /// Clears the previous user's progress and stops background saves from targeting them.
  func reset() {
    inFlightLoad = nil
    currentUserId = nil
    endSession()
    progress = .empty
    isLoaded = false
    didLoadFail = false
  }

  /// Resolves once every save requested so far has finished (succeeded, failed or been dropped).
  func waitForPendingSaves() async {
    await saveQueue?.value
  }

  private func endSession() {
    session += 1
    pending = []
    saveQueue = nil
    confirmed = .empty
  }

  private func replayPending() -> NuxProgress {
    pending.reduce(confirmed) { state, save in
      var next = state
      save.apply(&next)
      return next
    }
  }

  private func mutate(_ apply: @escaping (inout NuxProgress) -> Void, onSaved: (() -> Void)? = nil) {
    apply(&progress)
    guard let userId = currentUserId else { return }
    let save = PendingSave(userId: userId, session: session, apply: apply, onSaved: onSaved)
    pending.append(save)
    let previous = saveQueue
    saveQueue = Task {
      await previous?.value
      await self.persist(save)
    }
  }

  private func isCurrent(_ save: PendingSave) -> Bool {
    save.session == session && save.userId == currentUserId
  }

  private func persist(_ save: PendingSave) async {
    guard isCurrent(save) else { return }
    var draft = confirmed
    save.apply(&draft)
    if draft == confirmed {
      pending.removeAll { $0.id == save.id }
      return
    }
    do {
      try await service.saveNuxProgress(userId: save.userId, progress: draft)
    } catch {
      guard isCurrent(save) else { return }
      pending.removeAll { $0.id == save.id }
      progress = replayPending()
      logger.error("NUX progress save failed, rolled back: \(error.localizedDescription)")
      if !ViewModelHelpers.isCancellation(error) { errorReporter(error) }
      return
    }
    guard isCurrent(save) else { return }
    confirmed = draft
    pending.removeAll { $0.id == save.id }
    save.onSaved?()
  }
}
