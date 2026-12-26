import Foundation
import OSLog
import PostHog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "Analytics")

/// PostHog API key cascade: (1) Release.xcconfig embedded, (2) env var, (3) empty (disabled).
/// Same pattern as SupabaseConfig — never hardcode the key.
private func posthogAPIKey() -> String {
  let embedded = PostHogConfigEmbedded.apiKey
  if !embedded.isEmpty, !embedded.contains("placeholder") { return embedded }
  let fromEnv = ProcessInfo.processInfo.environment["POSTHOG_API_KEY"] ?? ""
  if !fromEnv.isEmpty { return fromEnv }
  return ""
}

/// Thin wrapper around PostHogSDK for app-wide analytics.
/// Named `Analytics` to avoid colliding with the SDK's own `PostHogConfig` class.
enum Analytics {
  static let apiKey = posthogAPIKey()
  private static let host = "https://us.i.posthog.com"

  /// Call once at app launch. Silently no-ops when the key is missing (debug without PostHog).
  /// `key` and `startSDK` are seams so tests can check the sequence without starting the real SDK.
  static func setup(key: String = apiKey, startSDK: (PostHogConfig) -> Void = { PostHogSDK.shared.setup($0) }) {
    guard !key.isEmpty else {
      logger.warning("POSTHOG_API_KEY not configured — analytics disabled")
      return
    }
    startSDK(makeConfig(key: key))
    transport.clearPersistedPersonProperties()
    logger.info("PostHog initialized")
  }

  /// The app reads no PostHog feature flags, so nothing needs the person properties that the SDK
  /// would otherwise attach to a launch-time /flags request.
  static func makeConfig(key: String) -> PostHogConfig {
    let config = PostHogConfig(projectToken: key, host: host)
    config.preloadFeatureFlags = false
    // SwiftUI only exposes hosting-controller class names (`NavigationStackHostingController<AnyView>`)
    // to the swizzled capture, so screens are named explicitly through `screen(_:)` instead.
    config.captureScreenViews = false
    // On by default in the SDK. It costs ~100 ms of main-thread time per tap, and under SwiftUI its
    // events name only the hosting controller, so they can't say where the frustration happened.
    config.rageClickConfig.enabled = false
    return config
  }

  /// Per-user "already sent" flags (email unset, onboarding started). Tests swap in an isolated suite.
  nonisolated(unsafe) static var defaults: UserDefaults = .standard

  /// Where events go. Tests swap in a recording double so nothing reaches PostHog.
  nonisolated(unsafe) static var transport: any AnalyticsTransport = PostHogTransport()

  /// Identify the authenticated user by opaque ID only (Chris, 2026-10-30): no email or other direct
  /// identifier is ever sent, so this takes none.
  private static func identify(userId: String, role: String? = nil) {
    guard !isOptedOut else { return }
    var properties: [String: Any] = ["platform": "ios"]
    if let role { properties["role"] = role }
    transport.identify(userId: userId, properties: properties)
    // Profiles identified by builds before ios#487 still hold `email`. Clean each once, not on every launch.
    let unsetKey = "analytics.emailUnsetDone.\(userId)"
    guard !defaults.bool(forKey: unsetKey) else { return }
    defaults.set(true, forKey: unsetKey)
    transport.unsetPersonProperties(["email"])
  }

  /// Applies the account's "Share usage analytics" setting, then identifies unless the account opted out.
  /// Fails closed: only an explicit `false` shares. `nil` means the users row could not be read (the metadata
  /// fallbacks carry no setting), so analytics stay off until a later sign-in or restore reads the real value.
  /// The column is NOT NULL DEFAULT false (web#1838), so a backend without it also stays opted out; iOS ships
  /// only after that migration is live.
  static func identify(user: User) {
    applyConsent(optOut: user.analyticsOptOut)
    identify(userId: user.id, role: user.role?.rawValue)
  }

  /// Opting out stops capture and drops the identity; Sentry error reporting is unaffected.
  static func applyConsent(optOut: Bool?) {
    isOptedOut = optOut != false
    if isOptedOut {
      // reset() first: the SDK's reset() deletes the persisted opt-out flag, so opting out before it
      // would leave the next launch opted in (posthog-ios PostHogStorage.reset). An SDK that is already
      // opted out keeps its flag: PostHogTransport.reset() skips it.
      transport.reset()
      transport.optOut()
    } else {
      transport.optIn()
    }
  }

  /// Mirrors the SDK's persisted opt-out so our own wrapper never hands it an event either.
  nonisolated(unsafe) private(set) static var isOptedOut = false

  /// Reset identity on sign-out so the next user gets a clean anonymous ID. An opted-out SDK has no identity
  /// to drop and keeps its persisted opt-out (see `PostHogTransport.reset()`).
  static func reset() {
    transport.reset()
  }

  /// Record a screen view. Names are shared across iPhone tabs and iPad sidebar destinations
  /// (`AppTab.screenName`, `AppDestination.rawValue`) so one breakdown covers both layouts.
  static func screen(_ name: String) {
    guard !isOptedOut else { return }
    transport.screen(name, properties: ["platform": "ios"])
  }

  /// Capture a named event with optional properties (platform always included).
  static func capture(_ event: String, properties: [String: Any] = [:]) {
    guard !isOptedOut else { return }
    var props = properties
    props["platform"] = "ios"
    transport.capture(event, properties: props)
  }
}

protocol AnalyticsTransport: Sendable {
  func identify(userId: String, properties: [String: Any])
  func reset()
  func optOut()
  func optIn()
  func unsetPersonProperties(_ keys: [String])
  /// Installs from before ios#487 persisted `email` as a person property; the SDK merges and never
  /// removes, so it must be cleared explicitly.
  func clearPersistedPersonProperties()
  func capture(_ event: String, properties: [String: Any])
  func screen(_ name: String, properties: [String: Any])
}

/// No-ops when the PostHog key is missing (debug without PostHog). `sdk` is a seam so tests can relaunch
/// real SDK instances on a loopback host.
struct PostHogTransport: AnalyticsTransport, @unchecked Sendable {
  private let sdk: PostHogSDK
  private let isConfigured: Bool

  init(sdk: PostHogSDK = .shared, isConfigured: Bool = !Analytics.apiKey.isEmpty) {
    self.sdk = sdk
    self.isConfigured = isConfigured
  }

  func identify(userId: String, properties: [String: Any]) {
    guard isConfigured else { return }
    sdk.identify(userId, userProperties: properties)
  }

  /// Skipped while the SDK is opted out: its reset() deletes the persisted opt-out, and its optOut() returns
  /// early when already opted out in memory, so nothing would write the flag back and the next launch would
  /// start opted in. optIn() then optOut() would re-persist it, but optIn() installs the lifecycle integration
  /// (capturing a pending Application Installed/Updated) and refreshes the push token. Nothing is lost: the
  /// identity was dropped when the SDK opted out, and the SDK refuses identify() while opted out.
  func reset() {
    guard isConfigured, !sdk.isOptOut() else { return }
    sdk.reset()
  }

  func optOut() {
    guard isConfigured else { return }
    sdk.optOut()
  }

  func optIn() {
    guard isConfigured else { return }
    sdk.optIn()
  }

  func unsetPersonProperties(_ keys: [String]) {
    guard isConfigured else { return }
    sdk.capture("$set", properties: ["$unset": keys])
  }

  func clearPersistedPersonProperties() {
    guard isConfigured else { return }
    sdk.resetPersonPropertiesForFlags(reloadFeatureFlags: false)
  }

  func capture(_ event: String, properties: [String: Any]) {
    guard isConfigured else { return }
    sdk.capture(event, properties: properties)
  }

  func screen(_ name: String, properties: [String: Any]) {
    guard isConfigured else { return }
    sdk.screen(name, properties: properties)
  }
}
