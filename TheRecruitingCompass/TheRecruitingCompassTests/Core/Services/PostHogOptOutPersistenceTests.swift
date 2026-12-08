import PostHog
import XCTest
@testable import TheRecruitingCompass

/// Pins the posthog-ios behaviour `Analytics.applyConsent`'s call order depends on: `reset()` deletes the
/// stored opt-out flag, so only `reset()` then `optOut()` survives into the next launch. Host is the discard
/// port on loopback, so nothing leaves the machine.
final class PostHogOptOutPersistenceTests: XCTestCase {
  nonisolated deinit {}

  private func launch(token: String) -> PostHogSDK {
    let config = PostHogConfig(projectToken: token, host: "http://127.0.0.1:9")
    config.preloadFeatureFlags = false
    config.captureApplicationLifecycleEvents = false
    config.captureScreenViews = false
    return PostHogSDK.with(config)
  }

  private func nextLaunchIsOptedOut(applying steps: (PostHogSDK) -> Void) -> Bool {
    let token = "persist-\(UUID().uuidString)"
    let first = launch(token: token)
    steps(first)
    first.close()
    let second = launch(token: token)
    defer { second.close() }
    return second.isOptOut()
  }

  func testResetThenOptOut_nextLaunchStaysOptedOut() {
    XCTAssertTrue(nextLaunchIsOptedOut { sdk in
      sdk.reset()
      sdk.optOut()
    })
  }

  func testOptOutThenReset_nextLaunchIsOptedInAgain() {
    XCTAssertFalse(
      nextLaunchIsOptedOut { sdk in
        sdk.optOut()
        sdk.reset()
      },
      "if this starts passing as opted-out, posthog-ios changed and the ordering rule can be revisited"
    )
  }

  // MARK: - Analytics relaunches (ios#653 round 3)
  // Each launch is a new SDK instance on one token, the way a cold start re-reads the same files, with
  // `Analytics` driving it through the real transport. Launch 0 seeds the state; the rest assert it holds.

  private var originalTransport: (any AnalyticsTransport)!
  private var originalDefaults: UserDefaults!
  private let suite = "posthog-relaunch-\(UUID().uuidString)"

  override func setUp() {
    super.setUp()
    originalTransport = Analytics.transport
    originalDefaults = Analytics.defaults
    Analytics.defaults = UserDefaults(suiteName: suite) ?? .standard
  }

  override func tearDown() {
    Analytics.transport = originalTransport
    Analytics.applyConsent(optOut: false)
    Analytics.defaults.removePersistentDomain(forName: suite)
    Analytics.defaults = originalDefaults
    super.tearDown()
  }

  private func user(optOut: Bool?) -> User {
    User(
      id: "relaunch-user", email: "pat@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player,
      analyticsOptOut: optOut
    )
  }

  /// Returns `isOptOut()` at the start of each launch, before that launch's restore runs.
  private func launchStates(_ launches: [(PostHogSDK) -> Void]) -> [Bool] {
    let token = "relaunch-\(UUID().uuidString)"
    return launches.map { restore in
      let sdk = launch(token: token)
      defer { sdk.close() }
      let optedOutAtStart = sdk.isOptOut()
      // A cold start begins with the wrapper's mirror at false; clear it without touching the SDK.
      Analytics.transport = PostHogTransport(sdk: sdk, isConfigured: false)
      Analytics.applyConsent(optOut: false)
      Analytics.transport = PostHogTransport(sdk: sdk, isConfigured: true)
      restore(sdk)
      return optedOutAtStart
    }
  }

  func testOptedOutAccount_restoredOnEveryLaunch_staysOptedOutAtEveryLaunchStart() {
    let restore: (PostHogSDK) -> Void = { _ in Analytics.identify(user: self.user(optOut: true)) }
    XCTAssertEqual(
      launchStates(Array(repeating: restore, count: 5)), [false, true, true, true, true],
      "restoring an opted-out account erased the persisted opt-out for the next launch"
    )
  }

  func testOptOutTwiceInOneLaunch_staysOptedOutAtEveryLaunchStart() {
    let restore: (PostHogSDK) -> Void = { _ in
      Analytics.applyConsent(optOut: true)
      Analytics.applyConsent(optOut: true)
    }
    XCTAssertEqual(
      launchStates(Array(repeating: restore, count: 4)), [false, true, true, true],
      "a second opt-out in one launch erased the persisted opt-out"
    )
  }

  func testUnknownSetting_startingOptedOut_staysOptedOutAtEveryLaunchStart() {
    let seed: (PostHogSDK) -> Void = { _ in Analytics.applyConsent(optOut: true) }
    let restore: (PostHogSDK) -> Void = { _ in Analytics.identify(user: self.user(optOut: nil)) }
    XCTAssertEqual(
      launchStates([seed] + Array(repeating: restore, count: 4)), [false, true, true, true, true],
      "an unknown setting erased the persisted opt-out"
    )
  }

  func testSignOutAndBackIn_whileOptedOut_staysOptedOutAtNextLaunchStart() {
    let restore: (PostHogSDK) -> Void = { _ in
      Analytics.identify(user: self.user(optOut: true))
      Analytics.reset()
      Analytics.identify(user: self.user(optOut: true))
    }
    XCTAssertEqual(
      launchStates(Array(repeating: restore, count: 3)), [false, true, true],
      "signing out and back in erased the persisted opt-out"
    )
  }

  func testReEnableSharing_afterRelaunch_resumesAndIdentifies() {
    var distinctIdAfterRestore: String?
    let states = launchStates([
      { _ in Analytics.applyConsent(optOut: true) },
      { _ in
        Analytics.identify(user: self.user(optOut: true))
        Analytics.applyConsent(optOut: false)
      },
      { sdk in
        Analytics.identify(user: self.user(optOut: false))
        distinctIdAfterRestore = sdk.getDistinctId()
      },
      { _ in Analytics.identify(user: self.user(optOut: false)) }
    ])

    XCTAssertEqual(states, [false, true, false, false], "turning sharing back on did not survive a relaunch")
    XCTAssertEqual(distinctIdAfterRestore, "relaunch-user")
  }

  func testSharingAccount_optsOut_dropsIdentityAndPersists() {
    var distinctIdAfterOptOut: String?
    let states = launchStates([
      { sdk in
        Analytics.identify(user: self.user(optOut: false))
        Analytics.applyConsent(optOut: true)
        distinctIdAfterOptOut = sdk.getDistinctId()
      },
      { _ in }
    ])

    XCTAssertEqual(states, [false, true])
    XCTAssertNotEqual(distinctIdAfterOptOut, "relaunch-user", "opting out kept the account's identity")
  }

  func testSharingAccount_signsOut_dropsIdentity() {
    var distinctIdAfterSignOut: String?
    _ = launchStates([{ sdk in
      Analytics.identify(user: self.user(optOut: false))
      Analytics.reset()
      distinctIdAfterSignOut = sdk.getDistinctId()
    }])

    XCTAssertNotEqual(distinctIdAfterSignOut, "relaunch-user", "signing out kept the account's identity")
  }
}
