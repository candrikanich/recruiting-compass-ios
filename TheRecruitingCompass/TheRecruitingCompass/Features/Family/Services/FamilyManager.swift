import Foundation
import OSLog
import SwiftUI
import Observation

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "FamilyManager")

@Observable
@MainActor
final class FamilyManager {
  nonisolated deinit {}
  static let shared = FamilyManager()

  var currentMember: FamilyMember?
  var familyMembers: [FamilyMember] = []
  var selectedAthleteId: String?
  var familyUnit: FamilyUnit?
  /// Drives the family-required gate. Stays `unknown` until the first read finishes (loading is not "no family").
  private(set) var membership: FamilyMembershipStatus = .unknown
  /// The newest family read failed, so the members on screen may be out of date.
  private(set) var didLastReadFail = false
  /// Server-resolved family labels by family unit id (from `/api/family/inbound-address`); empty on API versions
  /// without `familyLabel`, in which case the athlete switcher shows no family text.
  var familyLabels: [String: String] = [:]
  /// The label read the last family load started without waiting on; tests await it.
  private(set) var familyLabelsLoad: Task<Void, Never>?
  /// Every family the user belongs to, most recently joined first. A parent can be in several (web#1243).
  private(set) var memberships: [FamilyMember] = []
  /// Bumped whenever the user switches family, so the root views can rebuild and drop the old family's state.
  private(set) var familySwitchCount = 0
  /// Advanced by every `switchFamily`. A load or switch only applies while its epoch is the latest, so the last
  /// family the user picked wins over an older in-flight load or an earlier, slower switch.
  private var selectionEpoch = 0

  /// Advanced by `reset()`. A load only writes while its session is still current, so a request
  /// from before a sign-out can't land in a later session — even one for the same user.
  private var session = 0
  /// The load currently in flight. Concurrent callers in the same session await it instead of
  /// returning early with whatever state is already here.
  private var inFlightLoad: InFlightLoad?

  private struct InFlightLoad {
    let userId: String
    let session: Int
    let task: Task<Void, Never>
  }
  /// Decides per load whether the family comes from one embedded select. Off until the app wires the feature flag,
  /// so every other owner of a manager keeps the per-table reads.
  var isBootstrapEmbedEnabled: @MainActor () -> Bool = { false }
  private let bootstrapService: any FamilyBootstrapFetching
  private let bootstrapErrorReporter: @MainActor (Error) -> Void
  private let familyService: any FamilyManaging
  private let authManager: any AuthManaging
  private let inboundDraftsService: any InboundDraftsAPIManaging
  private let dashboardCache: DashboardCache
  private let defaults: UserDefaults
  private let now: @Sendable () -> Date
  /// When the last family read finished for `lastLoadedUserId`; the foreground trigger skips a reload inside its window.
  private var lastLoadedAt: Date?
  private var lastLoadedUserId: String?
  /// How long fetched labels stay valid. Labels derive from player names, which are edited on the web only (no
  /// rename path in this app), so a rename reaches the switcher by the next TTL expiry, family change or refresh.
  static let labelsTTL: TimeInterval = 600
  /// The family ids the cached labels were fetched for, and when. Set only by a successful fetch, so a failure retries.
  private var labelsFetchedFor: Set<String>?
  private var labelsFetchedAt: Date?

  var isParentViewingAthlete: Bool {
    guard let current = currentMember else { return false }
    return current.isParent && selectedAthleteId != nil
  }

  var selectedAthlete: FamilyMember? {
    guard let athleteId = selectedAthleteId else { return nil }
    return familyMembers.first { $0.id == athleteId }
  }

  /// What a parent is told when an action stays with the athlete they are viewing.
  var completeTaskRestrictionNotice: String {
    let name = selectedAthlete?.user?.fullName ?? ParentRestriction.fallbackAthleteName
    return ParentRestriction.completeTaskMessage(athleteName: name)
  }

  var athletes: [FamilyMember] {
    familyMembers.filter { $0.isAthlete }
  }

  /// The family every family-scoped read and write uses: the selected one for a multi-family parent.
  var familyUnitId: String? {
    if let familyUnitId = currentMember?.familyUnitId {
      return familyUnitId
    }
    return familyUnit?.id
  }

  /// One entry per family, labelled by its player; the switcher only shows when there are two or more.
  var familyChoices: [FamilySelection.Choice] {
    FamilySelection.choices(memberships: memberships, labels: familyLabels)
  }

  var membershipFamilyIds: Set<String> {
    Set(memberships.map(\.familyUnitId) + [familyUnitId].compactMap(\.self))
  }

  /// Whose cached dashboard may be shown to `userId` right now.
  func dashboardCacheScope(userId: String?) -> DashboardCacheScope? {
    guard let userId, let familyUnitId = resolvedFamilyUnitId, let currentMember,
          currentMember.userId == userId else { return nil }
    return DashboardCacheScope(
      userId: userId, familyUnitId: familyUnitId, athleteId: selectedAthlete?.userId ?? userId,
      role: currentMember.role
    )
  }

  /// `familyUnitId` normalized for inserts: nil (never "") when no family is loaded yet.
  var resolvedFamilyUnitId: String? { FamilyUnitID.normalized(familyUnitId) }

  init(
    familyService: (any FamilyManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    inboundDraftsService: (any InboundDraftsAPIManaging)? = nil,
    bootstrapService: (any FamilyBootstrapFetching)? = nil,
    bootstrapErrorReporter: @escaping @MainActor (Error) -> Void = {
      CrashReporting.reportDashboardFallback(.familyBootstrap, $0)
    },
    defaults: UserDefaults = .standard,
    dashboardCache: DashboardCache = .live,
    now: @escaping @Sendable () -> Date = { .now }
  ) {
    self.bootstrapService = bootstrapService ?? FamilyBootstrapService()
    self.bootstrapErrorReporter = bootstrapErrorReporter
    self.defaults = defaults
    self.dashboardCache = dashboardCache
    self.now = now
    self.inboundDraftsService = inboundDraftsService ?? InboundDraftsAPIService()
    self.familyService = familyService ?? FamilyServiceImpl(supabaseManager: .shared)
    self.authManager = authManager ?? AuthManager.shared
  }

  /// `forceFresh` waits out a load already in flight and then reads again: a membership change (join, leave,
  /// remove) must not be answered by a read that started before the change committed.
  /// `unlessFresherThan` lets a passive trigger (app foreground) skip the read when one finished inside that window;
  /// `forceFresh` always wins over it.
  func loadFamilyData(forceFresh: Bool = false, unlessFresherThan window: TimeInterval? = nil) async {
    guard let userId = authManager.user?.id else { return }
    if !forceFresh, let window, let lastLoadedAt, lastLoadedUserId == userId,
       now().timeIntervalSince(lastLoadedAt) < window {
      return
    }
    if forceFresh, let inFlight = inFlightLoad, inFlight.userId == userId, inFlight.session == session {
      await inFlight.task.value
      if inFlightLoad?.task == inFlight.task { inFlightLoad = nil }
    }
    if let inFlight = inFlightLoad, inFlight.userId == userId, inFlight.session == session {
      await inFlight.task.value
      return
    }
    let loadSession = session
    let task = Task { await performLoad(userId: userId, session: loadSession, forceFresh: forceFresh) }
    inFlightLoad = InFlightLoad(userId: userId, session: loadSession, task: task)
    await task.value
    if inFlightLoad?.task == task {
      inFlightLoad = nil
    }
  }

  private func performLoad(userId: String, session loadSession: Int, forceFresh: Bool) async {
    do {
      let epoch = selectionEpoch
      let bootstrap = await fetchBootstrap(userId: userId)
      guard isCurrent(userId, loadSession) else { return }
      let all = try await loadMemberships(userId: userId, bootstrap: bootstrap)
      guard isCurrent(userId, loadSession) else { return }
      memberships = all
      // Here, not when Home is drawn: access lost is access lost, whatever the flags say or which screen is up.
      dashboardCache.retain(userId: userId, familyUnitIds: Set(all.map(\.familyUnitId)))

      let players = try await loadPlayers(among: all, bootstrap: bootstrap)
      guard isCurrent(userId, loadSession), epoch == selectionEpoch else { return }
      retainCachedAthletes(in: all, players: players, userId: userId)

      // No client auto-create: the server creates the family at signup and the family-required gate is the
      // backstop for anyone left without one.
      if let familyId = FamilySelection.resolve(
        memberships: all,
        players: players,
        savedFamilyId: defaults.string(forKey: Self.savedFamilyKey(userId))
      ) {
        guard try await activate(
          familyId: familyId, userId: userId, session: loadSession, epoch: epoch, bootstrap: bootstrap
        ) else {
          return
        }
      } else {
        logger.warning("No family unit ID found for user \(userId)")
        // Left or removed from the last family: drop its cached rows too.
        currentMember = nil
        familyUnit = nil
        familyMembers = []
        selectedAthleteId = nil
        membership = FamilyGate.status(afterReading: nil)
      }
      guard isCurrent(userId, loadSession) else { return }
      didLastReadFail = false
      lastLoadedAt = now()
      lastLoadedUserId = userId
      // Display-only and a separate web request: it must not hold the family gate open.
      let familyIds = Set(all.map(\.familyUnitId))
      if forceFresh || labelsNeedRefresh(for: familyIds) {
        familyLabelsLoad = Task { await loadFamilyLabels(userId: userId, familyIds: familyIds, session: loadSession) }
      }
    } catch {
      logger.error("Failed to load family data: \(error.localizedDescription)")
      if isCurrent(userId, loadSession) {
        if !ViewModelHelpers.isCancellation(error) { didLastReadFail = true }
        membership = FamilyGate.status(afterFailedReadFrom: membership)
      }
    }
  }

  private func loadMemberships(userId: String, bootstrap: FamilyBootstrap?) async throws -> [FamilyMember] {
    if let bootstrap { return bootstrap.memberships }
    return try await familyService.getMemberships(userId: userId)
  }

  private func loadPlayers(among all: [FamilyMember], bootstrap: FamilyBootstrap?) async throws -> [FamilyPlayer] {
    if let bootstrap { return bootstrap.players }
    guard all.count > 1 else { return [] }
    return try await familyService.familyPlayers(among: all.map(\.familyUnitId))
  }

  /// The family in one read, or nil when the switch is off or the read failed: the caller then takes the per-table
  /// path. A cancelled load says nothing about the server and reports nothing.
  private func fetchBootstrap(userId: String) async -> FamilyBootstrap? {
    guard isBootstrapEmbedEnabled() else { return nil }
    do {
      return try await bootstrapService.fetchBootstrap(userId: userId)
    } catch {
      if !ViewModelHelpers.isCancellation(error) { bootstrapErrorReporter(error) }
      return nil
    }
  }

  /// Makes `familyId` the family everything reads from. Returns false when the session ended or a newer
  /// selection superseded this one mid-request. Moving off a previous family bumps `familySwitchCount`,
  /// whoever caused it, so the views rebuild instead of showing the old family's state.
  private func activate(
    familyId: String, userId: String, session loadSession: Int, epoch: Int, bootstrap: FamilyBootstrap? = nil
  ) async throws -> Bool {
    let unit: FamilyUnit?
    let members: [FamilyMember]
    if let family = bootstrap?.family(id: familyId) {
      (unit, members) = (family.unit, family.members)
    } else {
      unit = try await familyService.getFamilyUnit(id: familyId)
      members = try await familyService.fetchFamilyMembers(familyUnitId: familyId)
    }
    guard isCurrent(userId, loadSession), epoch == selectionEpoch else { return false }

    retainCachedAthletes(members.filter(\.isAthlete).map(\.userId), userId: userId, familyUnitId: familyId)
    let previousFamilyId = familyUnitId
    currentMember = memberships.first { $0.familyUnitId == familyId }
    familyUnit = unit
    membership = FamilyGate.status(afterReading: self.familyUnitId)
    familyMembers = members

    if currentMember?.isAthlete == true {
      selectedAthleteId = currentMember?.id
    } else if currentMember?.isParent == true, !familyMembers.contains(where: { $0.id == selectedAthleteId }) {
      // Nothing selected, or the selection belonged to another family the parent left or switched away from.
      // Default to the first linked athlete (deterministic for single-athlete families).
      selectedAthleteId = familyMembers.first { $0.isAthlete }?.id
    }
    if let previousFamilyId, previousFamilyId != familyId { familySwitchCount += 1 }
    return true
  }

  /// `players` covers every family only when there are several; `activate` reads the selected one's roster.
  private func retainCachedAthletes(in all: [FamilyMember], players: [FamilyPlayer], userId: String) {
    guard all.count > 1 else { return }
    for familyId in all.map(\.familyUnitId) {
      let athletes = players.filter { $0.familyUnitId == familyId }.compactMap(\.userId)
      retainCachedAthletes(athletes, userId: userId, familyUnitId: familyId)
    }
  }

  /// The user's own id stays: it is what their dashboard is saved under when no athlete is selected.
  private func retainCachedAthletes(_ athleteUserIds: [String], userId: String, familyUnitId: String) {
    dashboardCache.retain(athleteIds: Set(athleteUserIds + [userId]), userId: userId, familyUnitId: familyUnitId)
  }

  /// Switches a multi-family parent to another family they belong to and remembers the choice per user.
  func switchFamily(to familyId: String) async {
    guard memberships.contains(where: { $0.familyUnitId == familyId }),
          let userId = authManager.user?.id else { return }
    selectionEpoch += 1
    let epoch = selectionEpoch
    do {
      guard try await activate(familyId: familyId, userId: userId, session: session, epoch: epoch) else { return }
      defaults.set(familyId, forKey: Self.savedFamilyKey(userId))
    } catch {
      logger.error("Failed to switch family: \(error.localizedDescription)")
    }
  }

  private static func savedFamilyKey(_ userId: String) -> String { "selectedFamilyId.\(userId)" }

  private func labelsNeedRefresh(for familyIds: Set<String>) -> Bool {
    guard let labelsFetchedFor, let labelsFetchedAt, labelsFetchedFor == familyIds else { return true }
    return now().timeIntervalSince(labelsFetchedAt) >= Self.labelsTTL
  }

  /// Display-only, so a failure leaves the switcher without family text rather than failing the load.
  private func loadFamilyLabels(userId: String, familyIds: Set<String>, session loadSession: Int) async {
    do {
      let token = await authManager.currentAccessToken()
      let addresses = try await inboundDraftsService.fetchForwardingAddress(accessToken: token)
      guard isCurrent(userId, loadSession) else { return }
      familyLabels = Dictionary(
        addresses.compactMap { entry in
          FamilyLabel.display(label: entry.familyLabel, legacyName: nil).map { (entry.familyUnitId, $0) }
        },
        uniquingKeysWith: { first, _ in first }
      )
      labelsFetchedFor = familyIds
      labelsFetchedAt = now()
    } catch {
      logger.error("Failed to load family labels: \(error.localizedDescription)")
    }
  }

  /// Everyone the signed-in user can save for. A player gets only themselves; a parent gets every athlete in every
  /// family they belong to. Throws when a family can't be read, so a missing athlete is never mistaken for none.
  func athleteRecipients() async throws -> [AthleteRecipient] {
    guard let userId = authManager.user?.id else { return [] }
    let startedSession = session
    let families = memberships.isEmpty ? [currentMember].compactMap(\.self) : memberships
    let labels = Dictionary(familyChoices.map { ($0.id, $0.label) }, uniquingKeysWith: { first, _ in first })
    var recipients: [AthleteRecipient] = []
    for membership in families {
      let familyId = membership.familyUnitId
      let athletes: [FamilyMember]
      if !membership.isParent {
        athletes = [membership]
      } else if familyId == familyUnitId {
        athletes = self.athletes
      } else {
        athletes = try await familyService.fetchFamilyMembers(familyUnitId: familyId).filter(\.isAthlete)
        guard isCurrent(userId, startedSession) else { throw CancellationError() }
      }
      recipients += athletes.map { athlete in
        let name = athlete.user?.fullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return AthleteRecipient(
          userId: athlete.userId, familyUnitId: familyId,
          name: name.isEmpty ? labels[familyId] ?? String(localized: "Your athlete") : name,
          familyLabel: labels.count > 1 ? labels[familyId] : nil)
      }
    }
    return recipients
  }

  func selectAthlete(_ athleteId: String?) {
    selectedAthleteId = athleteId
  }

  func clearAthleteSelection() {
    selectedAthleteId = nil
  }

  /// Clears everything tied to the signed-in user. Call when the user signs out or changes;
  /// otherwise the next account starts on the previous account's family and athlete.
  func reset() {
    session += 1
    inFlightLoad = nil
    currentMember = nil
    memberships = []
    familyMembers = []
    selectedAthleteId = nil
    familyUnit = nil
    familyLabels = [:]
    labelsFetchedFor = nil
    labelsFetchedAt = nil
    lastLoadedAt = nil
    lastLoadedUserId = nil
    membership = .unknown
    didLastReadFail = false
  }

  /// A load that outlives its session (sign-out or account switch mid-request) must not
  /// write into the next one.
  private func isCurrent(_ userId: String, _ loadSession: Int) -> Bool {
    guard loadSession == session, authManager.user?.id == userId else {
      logger.debug("Discarding family data loaded for a previous session")
      return false
    }
    return true
  }

}
