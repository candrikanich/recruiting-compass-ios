import Foundation
import Observation
import OSLog

/// App-wide family entitlement state. Source of truth is `family_subscriptions` in Supabase;
/// this mirrors it for UI.
@Observable
@MainActor
final class EntitlementStore {
  nonisolated deinit {}

  /// The last fetched row. Read through `subscription`, which hides it once it belongs to a family other than the
  /// one last asked for, so a switch never shows (or grants writes from) the previous family's plan.
  private var fetchedSubscription: FamilySubscription?
  /// The server's word on a trial; nil for other plans, or when it didn't say.
  private var trialRunning: Bool?
  private(set) var isLoading = false
  private(set) var errorMessage: String?

  /// `true` once `load(familyUnitId:)` has completed at least once (success, no-family, or error).
  /// Lets callers distinguish "not yet loaded" from "loaded, no subscription row exists" — both
  /// leave `subscription` nil, but only the latter should render `planLabel`/`canWrite` as final.
  var hasLoaded: Bool { didLoad && loadedFamilyUnitId == selectedFamilyUnitId }
  private var didLoad = false
  private var loadedFamilyUnitId: String?
  /// The family of the latest `load` call, set before its fetch starts.
  private var requestedFamilyUnitId: String?

  /// Reads the app's selected family, so every read below follows a family switch the instant it happens rather
  /// than when some screen next calls `load`. Without one, the latest `load`'s family stands in.
  private let currentSelection: (@MainActor () -> String?)?

  private var selectedFamilyUnitId: String? {
    if let currentSelection { return currentSelection() }
    return requestedFamilyUnitId
  }

  var subscription: FamilySubscription? {
    fetchedSubscription?.familyUnitId == selectedFamilyUnitId ? fetchedSubscription : nil
  }

  /// Server flag hiding the trial day count while trials are held. Display-only; defaults to showing
  /// the countdown whenever the signal is unavailable (older server, error).
  private(set) var trialCountdownVisible = true

  /// The last completed load had no family to look up — a setup step, not a failure.
  private var loadedWithoutFamily = false

  /// Advanced by `reset()`; a fetch only applies while its session is still current.
  private var session = 0

  /// Advanced by every `load`; a result applies only if no later load has already applied, so an older
  /// answer cannot overwrite a newer one.
  private var loadEpoch = 0
  private var lastAppliedEpoch = 0

  /// Fetches still running for the current session. `isLoading` stays true until the last one returns, so a
  /// cancelled load cannot clear the spinner while another load for the same family is still in flight.
  private var loadsInFlight = 0

  /// The newest older failure held back while a newer load was in flight.
  private var suppressedFailure: Outcome?

  private let service: any EntitlementManaging
  private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "EntitlementStore")

  /// `false` while the plan is unknown (loading or failed), so never block on this: use `isReadOnly`.
  var canWrite: Bool { writeAccess == true }
  /// nil while the plan, or the server's word on a trial, is unknown.
  var writeAccess: Bool? { subscription?.canWrite(trialRunning: trialRunning) }
  /// "Your free trial ends {date}." for the Plan screen, or nil outside a visible, running trial.
  var trialEndsMessage: String? {
    isReadOnly ? nil : subscription?.trialEndsMessage(countdownVisible: trialCountdownVisible)
  }

  /// The Plan screen's trial line, or nil to hide it. Like web's Plan page: parents only (only a parent can buy),
  /// never beside a plan-load error, and only while `trialEndsMessage` shows, so it follows the countdown hold.
  func planTrialLine(for role: UserRole?) -> String? {
    guard role == .parent, errorMessage == nil, let trialEndsMessage else { return nil }
    return "\(trialEndsMessage) \(TrialCopy.afterTrialCopy)"
  }

  /// Days to show in the slim trial banner, or nil to keep it hidden.
  var trialBannerDays: Int? {
    isReadOnly ? nil : subscription?.trialBannerDays(countdownVisible: trialCountdownVisible)
  }

  func planLabel(for role: UserRole?) -> String {
    if let subscription {
      return subscription.planLabel(role: role, countdownVisible: trialCountdownVisible, trialRunning: trialRunning)
    }
    return loadedWithoutFamily && hasLoaded ? PlanLabel.noFamily : PlanLabel.unavailable
  }

  init(
    service: any EntitlementManaging = EntitlementServiceImpl(supabaseManager: .shared),
    selectedFamilyUnitId: (@MainActor () -> String?)? = nil
  ) {
    self.service = service
    self.currentSelection = selectedFamilyUnitId
  }

  /// Forgets the previous family's plan on sign-out or account switch.
  func reset() {
    session += 1
    fetchedSubscription = nil
    trialRunning = nil
    trialCountdownVisible = true
    errorMessage = nil
    isLoading = false
    loadsInFlight = 0
    suppressedFailure = nil
    lastAppliedEpoch = loadEpoch
    didLoad = false
    loadedFamilyUnitId = nil
    requestedFamilyUnitId = nil
    loadedWithoutFamily = false
  }

  /// Re-reads the selected family's plan: it can lapse, or be paid for on another device, while the app is open.
  func refresh() async {
    await load(familyUnitId: selectedFamilyUnitId)
  }

  func load(familyUnitId: String?) async {
    loadEpoch += 1
    let epoch = loadEpoch
    requestedFamilyUnitId = familyUnitId
    guard let familyUnitId else {
      // This call overtakes any fetch in flight, which will now return early, so it must clear `isLoading` itself.
      fetchedSubscription = nil
      errorMessage = nil
      isLoading = false
      loadedWithoutFamily = true
      loadedFamilyUnitId = nil
      didLoad = true
      suppressedFailure = nil
      // `lastAppliedEpoch` stays put: the family guard already drops answers for a family no longer requested, and
      // advancing it here would drop a slow answer for a family that is requested again by the time it lands.
      return
    }
    isLoading = true
    loadsInFlight += 1
    let loadSession = session
    async let countdownVisible = fetchCountdownVisible()
    let result: Result<FetchedPlan, Error>
    do {
      result = .success(try await fetchPlan(familyUnitId: familyUnitId))
    } catch {
      result = .failure(error)
    }
    let visible = await countdownVisible
    guard loadSession == session else { return }
    loadsInFlight -= 1
    isLoading = loadsInFlight > 0
    // A load ends without an answer when its view's `.task` is cancelled (Settings' load is cancelled the moment
    // Plan is pushed, which is not a failed load) or when the family/epoch guard drops it: judge by family, not by
    // being the latest call, so an earlier answer for the family now selected is valid while one for a family the
    // user switched away from must never apply. Either way, if it was the last fetch running, a held failure has
    // no newer answer left to wait for and settles now.
    let cancelled: Bool
    if case .failure(let error) = result { cancelled = Self.isCancellation(error) } else { cancelled = false }
    guard !cancelled, familyUnitId == requestedFamilyUnitId, epoch > lastAppliedEpoch else {
      settleSuppressedFailure()
      return
    }
    let outcome = Outcome(familyUnitId: familyUnitId, epoch: epoch, result: result, countdownVisible: visible)
    // An older failure must not revoke a plan or flash an error while a newer load is still on its way; that
    // load answers for itself. It is kept in case that load ends without an answer (see `settleSuppressedFailure`).
    if case .failure = result, epoch < loadEpoch, loadsInFlight > 0 {
      suppressedFailure = outcome
      return
    }
    apply(outcome)
  }

  private struct FetchedPlan {
    let subscription: FamilySubscription?
    let trialRunning: Bool?
  }

  private struct Outcome {
    let familyUnitId: String
    let epoch: Int
    let result: Result<FetchedPlan, Error>
    let countdownVisible: Bool
  }

  private func apply(_ outcome: Outcome) {
    suppressedFailure = nil
    lastAppliedEpoch = outcome.epoch
    didLoad = true
    loadedFamilyUnitId = outcome.familyUnitId
    loadedWithoutFamily = false
    trialCountdownVisible = outcome.countdownVisible
    switch outcome.result {
    case .success(let fetched):
      fetchedSubscription = fetched.subscription
      trialRunning = fetched.trialRunning
      errorMessage = nil
    case .failure(let error):
      fetchedSubscription = nil
      // fetchSubscription has no typed error of its own (raw Supabase SDK
      // errors) -- never surface that wording to the user directly.
      errorMessage = String(localized: "Unable to load your plan. Please try again.")
      logger.error("Failed to load entitlement: \(error.localizedDescription)")
    }
  }

  /// A load that ended without an answer (cancelled or dropped) and was the last one running leaves a suppressed
  /// older failure as the only answer there will be; showing it beats a blank with no retry prompt. Discarded
  /// instead when it no longer matches the requested family. Anything newer that applied has already discarded it.
  private func settleSuppressedFailure() {
    guard loadsInFlight == 0, let failure = suppressedFailure else { return }
    suppressedFailure = nil
    guard failure.familyUnitId == requestedFamilyUnitId else { return }
    apply(failure)
  }

  private func fetchPlan(familyUnitId: String) async throws -> FetchedPlan {
    let subscription = try await service.fetchSubscription(familyUnitId: familyUnitId)
    guard subscription?.status == .trialing else { return FetchedPlan(subscription: subscription, trialRunning: nil) }
    do {
      let running = try await service.fetchCanWrite(familyUnitId: familyUnitId)
      return FetchedPlan(subscription: subscription, trialRunning: running)
    } catch {
      if Self.isCancellation(error) { throw error }
      // Unknown blocks nothing: the server still decides when the change is sent.
      logger.info("Trial check unavailable: \(error.localizedDescription)")
      return FetchedPlan(subscription: subscription, trialRunning: nil)
    }
  }

  private func fetchCountdownVisible() async -> Bool {
    do {
      return try await service.fetchTrialCountdownVisible()
    } catch {
      logger.info("Trial countdown flag unavailable, showing countdown: \(error.localizedDescription)")
      return true
    }
  }

  private static func isCancellation(_ error: Error) -> Bool {
    error is CancellationError || (error as? URLError)?.code == .cancelled
  }
}
