import Foundation
import Observation

/// Per-screen gate for family-scoped writes. A read-only plan stops the write before it is sent and explains why;
/// a write the server refuses anyway while the plan is read-only gets the same explanation, not "permission denied".
///
/// `isReadOnly` defaults to "never" so a screen that is not wired to the entitlement store fails open: the server
/// stays the authority and a writable family is never blocked.
@Observable
@MainActor
final class WriteGate {
  nonisolated deinit {}

  // Web (web#1234) shows the same words.
  static let noticeTitle = String(localized: "Read-only plan")
  /// For a parent, who can choose a plan.
  static let subscriptionMessage = String(
    localized: "Your plan is read-only right now. Choose a plan to add or change anything."
  )
  /// For everyone else (an athlete is often a minor and cannot buy in the app, Chris 2026-11-24): no price, no
  /// pressure, and the same ask-a-parent line the Plan screen shows.
  static let askAParentMessage = String(
    localized: "Your plan is read-only right now. A parent can choose a plan for your family."
  )
  static let viewPlanButton = String(localized: "See your plan")
  static let closeButton = String(localized: "Close")

  /// Only a parent is told to choose a plan; a missing role fails closed to the neutral line.
  static func message(for role: UserRole?) -> String {
    role == .parent ? subscriptionMessage : askAParentMessage
  }

  /// Decides blocking: true only when the plan is known to be read-only, so a writable family is never blocked.
  @ObservationIgnored var isReadOnly: @MainActor () -> Bool = { false }
  /// Decides mapping of a refused write: true whenever the plan is not known to be writable (loading, failed load,
  /// read-only). The server has already refused by then, so "permission denied" would only mislead. Falls back to
  /// `isReadOnly` for a screen that is not wired to the store.
  @ObservationIgnored var cannotWrite: (@MainActor () -> Bool)?
  /// True when the plan could not be read, as opposed to read and found read-only.
  @ObservationIgnored var isPlanUnknown: @MainActor () -> Bool = { false }
  /// Who is asking, so the notice can tell a parent to choose a plan and anyone else to ask a parent. Re-read on every use.
  @ObservationIgnored var role: @MainActor () -> UserRole? = { nil }
  /// Re-reads the plan, which may have changed since the app last looked.
  @ObservationIgnored var refresh: @MainActor () async -> Void = {}
  var isShowingNotice = false
  @ObservationIgnored private var isCheckingPlan = false

  /// Only a parent can choose a plan, so only a parent is offered the way there.
  var offersPlan: Bool { role() == .parent }

  /// The notice text for whoever is signed in now.
  var noticeMessage: String { Self.message(for: role()) }

  /// Reads the plan from the app's entitlement store: blocks on a known read-only plan, maps on any unwritable one.
  func attach(to store: EntitlementStore, role: @escaping @MainActor () -> UserRole?) {
    isReadOnly = { store.isReadOnly }
    cannotWrite = { !store.canWrite }
    isPlanUnknown = { store.subscription == nil }
    refresh = { await store.refresh() }
    self.role = role
  }

  /// For a save: a plan that looks read-only is read again first, because it may have been paid for on another
  /// device. True, with the notice showing, when it still is or can't be read. A second tap during the check is
  /// refused quietly, so one save never becomes two.
  func blocksWrite() async -> Bool {
    guard !isCheckingPlan else { return true }
    isCheckingPlan = true
    defer { isCheckingPlan = false }
    guard await isStillReadOnly() else { return false }
    isShowingNotice = true
    return true
  }

  /// Re-reads a plan that looks read-only, for a save that shows its own message instead of the notice.
  func isStillReadOnly() async -> Bool {
    guard isReadOnly() else { return false }
    await refresh()
    return (cannotWrite ?? isReadOnly)()
  }

  /// For opening a form or asking to confirm, before anything is typed: answers at once from the last known plan.
  func blocksWrite() -> Bool {
    guard isReadOnly() else { return false }
    isShowingNotice = true
    Task { await closeNoticeIfRenewed() }
    return true
  }

  /// A plan paid for on another device shows up here, and the notice would then be wrong.
  func closeNoticeIfRenewed() async {
    await refresh()
    if cannotWrite?() == false { isShowingNotice = false }
  }

  /// What to say when the server turned down a write: the subscription message if the plan is why, else nil. Re-reads
  /// the plan first, since a plan that ended while the app was open still looks active here.
  ///
  /// When the plan then can't be read, it isn't blamed if it last read as writable (a founding family must never be
  /// told otherwise), or if the write simply matched nothing, which is also how an item already gone looks.
  func explanation(for error: Error) async -> String? {
    guard isWriteRefused(error) else { return nil }
    let wasWritable = cannotWrite?() == false
    await refresh()
    if isPlanUnknown(), wasWritable || matchedNothing(error) { return nil }
    return (cannotWrite ?? isReadOnly)() ? noticeMessage : nil
  }
}
