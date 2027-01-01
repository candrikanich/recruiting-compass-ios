import Foundation
import OSLog
import Supabase
import SwiftUI

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "Analytics")

/// `returned_within_7_days` and `second_action_kind`. The rules are web's, in its `docs/analytics-events.md`; change
/// both together. Each is sent once per person per install, with the role only. Nothing is kept for an account that
/// hasn't agreed to analytics, and no launch or save waits for, or hears about, anything here.
@MainActor
final class RetentionAnalytics {
  nonisolated deinit {}

  enum ActionKind: String, Sendable { case school, coach, interaction, event }

  /// The `users` row as the server has it now.
  struct ServerAccount: Decodable, Sendable {
    let analyticsOptOut: Bool?
    let createdAt: String

    enum CodingKeys: String, CodingKey {
      case analyticsOptOut = "analytics_opt_out"
      case createdAt = "created_at"
    }
  }

  /// Tests swap in their own, as with `Analytics.transport`.
  static var shared = RetentionAnalytics()

  private static let returnKeyPrefix = "analytics.returnedWithin7DaysSent."
  private static let kindKeyPrefix = "analytics.secondActionKind."
  private static let sent = "sent"
  /// Older accounts may have done two kinds of action before either app recorded them. Web uses the same date.
  private static let secondKindAccountsSince = Date(timeIntervalSince1970: 1_798_761_600) // 2027-01-01T00:00:00Z

  private let account: @MainActor () -> User?
  private let readAccount: @MainActor (String) async throws -> ServerAccount?
  private let now: () -> Date
  private let timeZone: () -> TimeZone
  private var beingConfirmed: Set<String> = []

  init(
    account: @escaping @MainActor () -> User? = { AuthManager.shared.isAuthenticated ? AuthManager.shared.user : nil },
    readAccount: @escaping @MainActor (String) async throws -> ServerAccount? = {
      try await RetentionAnalytics.serverAccount(id: $0, using: .shared)
    },
    now: @escaping () -> Date = { .now },
    timeZone: @escaping () -> TimeZone = { .current }
  ) {
    self.account = account
    self.readAccount = readAccount
    self.now = now
    self.timeZone = timeZone
  }

  /// A save takes this when it starts and hands it back to `recordAction`.
  var actorId: String? { account()?.id }

  /// Call when the app comes to the front signed in. The task is for tests; nothing else waits on it.
  @discardableResult
  func recordReturnVisit() -> Task<Void, Never>? {
    let visitedAt = now()
    let zone = timeZone()
    let isInWindow = { (createdAt: String) in
      guard let created = Self.date(createdAt) else { return false }
      return (1...7).contains(Self.calendarDays(from: created, to: visitedAt, in: zone))
    }
    guard let user = measurableAccount(), isInWindow(user.createdAt) else { return nil }
    let key = Self.returnKeyPrefix + user.id
    guard !Analytics.defaults.bool(forKey: key) else { return nil }
    return confirmThenSend(
      "returned_within_7_days", key: key, userId: user.id, stillCounts: isInWindow,
      mark: { Analytics.defaults.set(true, forKey: key) })
  }

  /// Call only after a save succeeded, with the `actorId` taken when it started.
  @discardableResult
  func recordAction(_ kind: ActionKind, by actorId: String?) -> Task<Void, Never>? {
    let isCounted = { (createdAt: String) in
      Self.date(createdAt).map { $0 >= Self.secondKindAccountsSince } ?? false
    }
    guard let user = measurableAccount(), user.id == actorId, isCounted(user.createdAt) else { return nil }
    let key = Self.kindKeyPrefix + user.id
    let stored = Analytics.defaults.string(forKey: key)
    guard stored != kind.rawValue, stored != Self.sent else { return nil }
    guard stored != nil else {
      Analytics.defaults.set(kind.rawValue, forKey: key)
      return nil
    }
    return confirmThenSend(
      "second_action_kind", key: key, userId: user.id, stillCounts: isCounted,
      mark: { Analytics.defaults.set(Self.sent, forKey: key) })
  }

  /// The signed-in account, only while it is known to allow analytics.
  private func measurableAccount() -> User? {
    guard !Analytics.isOptedOut, let user = account(), user.analyticsOptOut == false else { return nil }
    return user
  }

  /// The loaded account can be old, and web writes the same setting, so it is read again before an event goes out.
  /// The once-only mark is used up only when the event is sent.
  private func confirmThenSend(
    _ event: String, key: String, userId: String,
    stillCounts: @escaping (String) -> Bool, mark: @escaping () -> Void
  ) -> Task<Void, Never>? {
    guard beingConfirmed.insert(key).inserted else { return nil }
    return Task {
      defer { beingConfirmed.remove(key) }
      let row: ServerAccount?
      do {
        row = try await readAccount(userId)
      } catch {
        logger.debug("\(event) not sent: the account couldn't be read")
        return
      }
      // The server's signup date too: a profile read that fell back to sign-in metadata dates the account "now".
      guard let row, row.analyticsOptOut == false, stillCounts(row.createdAt),
            let user = measurableAccount(), user.id == userId else { return }
      mark()
      // A visit can be noticed before the sign-in identify has run.
      Analytics.identify(userId: user.id, role: user.role?.rawValue)
      Analytics.capture(event, properties: user.role.map { ["role": $0.rawValue] } ?? [:])
    }
  }

  static func serverAccount(id: String, using manager: SupabaseManager) async throws -> ServerAccount? {
    let rows: [ServerAccount] = try await manager.client
      .from("users")
      .select("analytics_opt_out,created_at")
      .eq("id", value: id)
      .execute()
      .value
    return rows.first
  }

  /// Calendar days, so a daylight saving change moves no edge. Both dates are read in `zone`, then counted in UTC,
  /// where no day is short or missing its midnight.
  private static func calendarDays(from start: Date, to end: Date, in zone: TimeZone) -> Int {
    var local = Calendar(identifier: .gregorian)
    local.timeZone = zone
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = .gmt
    func day(_ date: Date) -> Date? { utc.date(from: local.dateComponents([.year, .month, .day], from: date)) }
    guard let first = day(start), let last = day(end) else { return 0 }
    return utc.dateComponents([.day], from: first, to: last).day ?? 0
  }

  private static func date(_ timestamp: String) -> Date? {
    (try? Date(timestamp, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
      ?? (try? Date(timestamp, strategy: Date.ISO8601FormatStyle()))
  }
}

// MARK: - Visits

private struct ReturnVisitTracking: ViewModifier {
  struct State: Equatable {
    let userId: String?
    let createdAt: String?
    let optOut: Bool?
    let isInFront: Bool
  }

  let account: User?
  let record: @MainActor () -> Void
  @Environment(\.scenePhase) private var scenePhase

  func body(content: Content) -> some View {
    let state = State(
      userId: account?.id, createdAt: account?.createdAt, optOut: account?.analyticsOptOut,
      isInFront: scenePhase == .active)
    content.onChange(of: state, initial: true) { _, new in
      if new.isInFront, new.userId != nil { record() }
    }
  }
}

extension View {
  /// A visit is the app in front with a signed-in account: at launch, on coming back, and on signing in. A launch in
  /// the background is not one.
  func tracksReturnVisits(
    account: User?, record: @escaping @MainActor () -> Void = { RetentionAnalytics.shared.recordReturnVisit() }
  ) -> some View {
    modifier(ReturnVisitTracking(account: account, record: record))
  }
}
