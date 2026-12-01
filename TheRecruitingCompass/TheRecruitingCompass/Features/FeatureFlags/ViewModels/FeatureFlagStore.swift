import Foundation
import SwiftUI
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "FeatureFlags")

/// Remote kill switches. A feature is on unless the server lists its key. The last server answer is persisted so a
/// cold launch honours it before the first refresh returns; with nothing persisted (first install) or on a missing
/// RPC, an error or being offline, the store fails open for every key except those that `failsClosed` (`paywall`),
/// which stay off until a server answer exists.
@Observable
@MainActor
final class FeatureFlagStore {
  static let persistedKey = "featureFlags.disabledKeys"

  private(set) var disabled: Set<FeatureKey>
  private(set) var hasResolvedInitialState = false
  /// A server answer exists: persisted from an earlier launch or received this launch. Fail-closed keys wait on it.
  private var hasServerAnswer: Bool

  private let service: FeatureFlagFetching
  private let defaults: UserDefaults
  /// The fetch now running. Launch, foreground and the billing gate can ask at once; they share it.
  private var inFlight: Task<Void, Never>?

  init(service: FeatureFlagFetching = FeatureFlagService(), defaults: UserDefaults = .standard) {
    self.service = service
    self.defaults = defaults
    let persisted = defaults.stringArray(forKey: Self.persistedKey)
    hasServerAnswer = persisted != nil
    disabled = Set((persisted ?? []).compactMap(FeatureKey.init(rawValue:)))
  }

  nonisolated deinit {}

  func isEnabled(_ key: FeatureKey) -> Bool {
    if key.failsClosed, !hasServerAnswer { return false }
    return !disabled.contains(key)
  }

  /// The answer for a decision that must not run on a guess (starting the purchase SDK): waits for the cold-launch
  /// refresh, then reads the key. A fail-closed key stays off if the server never answered in time.
  ///
  /// Fetches itself when nothing has asked the server this launch, so billing never decides on a store nobody
  /// refreshed, whichever store it was handed (ios#703).
  func isEnabledOnceResolved(_ key: FeatureKey, timeout: Duration = .seconds(3)) async -> Bool {
    if !hasResolvedInitialState, inFlight == nil { startFetch() }
    await waitForInitialState(timeout: timeout)
    return isEnabled(key)
  }

  /// Deep links and push taps that arrive on a cold launch wait here so they are routed against the server's
  /// current answer, not just the persisted one. Gives up after `timeout` (offline, slow or missing RPC), leaving
  /// fail-open keys on and fail-closed keys off.
  func waitForInitialState(timeout: Duration = .seconds(3)) async {
    let deadline = ContinuousClock.now + timeout
    while !hasResolvedInitialState, ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(25))
    }
  }

  /// On error the last known state stands: a flaky network shouldn't switch a killed feature back on.
  /// A call while a fetch is running waits for that fetch instead of starting another.
  func refresh() async {
    await (inFlight ?? startFetch()).value
  }

  @discardableResult
  private func startFetch() -> Task<Void, Never> {
    let fetch = Task {
      defer {
        hasResolvedInitialState = true
        inFlight = nil
      }
      do {
        let keys = try await service.fetchDisabledFeatureKeys()
        disabled = Set(keys.compactMap(FeatureKey.init(rawValue:)))
        hasServerAnswer = true
        defaults.set(disabled.map(\.rawValue).sorted(), forKey: Self.persistedKey)
      } catch {
        logger.info("Feature flag refresh failed: \(error.localizedDescription, privacy: .public)")
      }
    }
    inFlight = fetch
    return fetch
  }
}

extension FeatureFlagStore? {
  /// Views read the store as an optional environment value. With no store, fail-open keys stay on (previews and
  /// tests) and fail-closed keys are off, since no server answer exists.
  @MainActor
  func isEnabled(_ key: FeatureKey) -> Bool {
    self?.isEnabled(key) ?? !key.failsClosed
  }
}

/// Enforces a kill switch at the destination itself, so every present and future entry point is covered
/// without each call site remembering to check. The wrapped content is never built while the feature is off.
private struct FeatureGateModifier: ViewModifier {
  let key: FeatureKey
  @Environment(FeatureFlagStore.self) private var flags: FeatureFlagStore?
  /// Fixed on first appearance: a switch never interrupts a flow already on screen.
  @State private var admitted: Bool?
  @Environment(\.dismiss) private var dismiss

  func body(content: Content) -> some View {
    let allowed = admitted ?? flags.isEnabled(key)
    Group {
      if allowed {
        content
      } else {
        ContentUnavailableView {
          Label("Temporarily Unavailable", systemImage: "pause.circle")
        } description: {
          Text("This feature is turned off right now. Please check back soon.")
        } actions: {
          Button("Close") { dismiss() }
        }
      }
    }
    .onAppear { if admitted == nil { admitted = allowed } }
  }
}

extension View {
  func featureGated(_ key: FeatureKey) -> some View {
    modifier(FeatureGateModifier(key: key))
  }
}
