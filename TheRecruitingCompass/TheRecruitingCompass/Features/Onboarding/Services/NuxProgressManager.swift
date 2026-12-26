import Foundation
import Observation
import OSLog
import Sentry

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "NuxProgressManager")

/// Manages NUX (New User Experience) checklist progress. Mutations apply locally first so the UI answers
/// at once, then save to the server one at a time. Nothing is sent until the user's saved progress has been
/// read, since a save built on a blank copy would erase what the server has; changes wait until then.
/// `confirmed` is the last state the server is known to hold: a failed save falls back to it (plus any saves
/// still waiting), never over a later success, and analytics fire only after the save they describe succeeded.
/// A repeat load that a save succeeded during may have read the row before it, so its result is set aside.
/// Mirrors web's `persistProgress`.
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
  /// The saved progress has never been read, so `progress` is only a blank start. A failed reload is not this:
  /// the last good copy is still shown.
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
  /// Advanced on every change of user; a fetch or save only applies while its session is still current.
  private var session = 0
  @ObservationIgnored private var inFlightLoad: (userId: String, task: Task<Void, Never>)?
  /// nil until this user's progress has been read.
  @ObservationIgnored private var confirmed: NuxProgress?
  /// Saves the server has accepted. Counted because `confirmed` can change and change back.
  @ObservationIgnored private var acceptedSaveCount = 0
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
    let acceptedAtStart = acceptedSaveCount
    do {
      let fetched = try await service.fetchNuxProgress(userId: userId)
      guard loadSession == session, currentUserId == userId else { return }
      if acceptedSaveCount == acceptedAtStart { confirmed = fetched }
      progress = replayPending()
      didLoadFail = false
      isLoaded = true
      logger.info("NUX progress loaded for user \(userId, privacy: .private) (\(self.progress.checklist.completedCount)/\(NuxChecklistKey.allCases.count))")
      sendPending()
    } catch {
      guard loadSession == session, currentUserId == userId else { return }
      logger.error("Failed to load NUX progress: \(error.localizedDescription)")
      progress = replayPending()
      didLoadFail = confirmed == nil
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
    // Checked again here: a visit made before the load must not replace the server's earlier one.
    mutate { $0.firstVisits[key] = $0.firstVisits[key] ?? now }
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

  /// Resolves once every save that can be sent has finished (succeeded, failed or been dropped). Saves still
  /// waiting for progress to be read stay waiting.
  func waitForPendingSaves() async {
    await saveQueue?.value
  }

  private func endSession() {
    session += 1
    pending = []
    saveQueue = nil
    confirmed = nil
  }

  private func replayPending() -> NuxProgress {
    pending.reduce(confirmed ?? .empty) { state, save in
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
    sendPending()
  }

  /// Queues a pass over the waiting saves, oldest first. Sends nothing until progress has been read.
  private func sendPending() {
    let previous = saveQueue
    let queuedSession = session
    saveQueue = Task {
      await previous?.value
      while queuedSession == session, let confirmed, let save = pending.first {
        await persist(save, onto: confirmed)
      }
    }
  }

  /// `session` advances on every change of user, so this also rules out another account's save.
  private func isCurrent(_ save: PendingSave) -> Bool {
    save.session == session
  }

  private func persist(_ save: PendingSave, onto server: NuxProgress) async {
    var draft = server
    save.apply(&draft)
    if draft == server {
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
    acceptedSaveCount += 1
    pending.removeAll { $0.id == save.id }
    save.onSaved?()
  }
}
