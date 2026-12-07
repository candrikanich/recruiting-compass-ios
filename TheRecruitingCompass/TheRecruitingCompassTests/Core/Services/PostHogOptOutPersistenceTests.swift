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
}
