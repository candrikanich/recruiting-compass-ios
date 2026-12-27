import XCTest
@testable import TheRecruitingCompass

final class FoundingBannerTests: XCTestCase {
  private func subscription(_ status: SubscriptionStatus, family: String = "fam-1") -> FamilySubscription {
    FamilySubscription(
      familyUnitId: family, status: status, source: "test", trialEndsAt: nil, currentPeriodEnd: nil
    )
  }

  func testShowsForFoundingFamilyThatHasNotDismissed() {
    XCTAssertTrue(FoundingBanner.isVisible(subscription: subscription(.founding), isDismissed: false))
  }

  func testHiddenForEveryNonFoundingStatus() {
    let others: [SubscriptionStatus] = [.trialing, .active, .comp, .readOnly, .unknown]
    for status in others {
      XCTAssertFalse(FoundingBanner.isVisible(subscription: subscription(status), isDismissed: false), "\(status)")
    }
  }

  func testHiddenWhileSubscriptionIsUnknownOrNotLoaded() {
    XCTAssertFalse(FoundingBanner.isVisible(subscription: nil, isDismissed: false))
  }

  func testHiddenOnceDismissed() {
    XCTAssertFalse(FoundingBanner.isVisible(subscription: subscription(.founding), isDismissed: true))
  }

  func testCopyIsTheWebWording() {
    XCTAssertEqual(FoundingBanner.title, "Founding Family: free for life")
    XCTAssertEqual(
      FoundingBanner.condition, "For as long as your family account stays active and we offer the service."
    )
  }

  // web#2465: the plan label says "free for life", so the condition must sit with it on the Plan screen.
  func testPlanScreenStatesTheTermsCondition() {
    XCTAssertTrue(
      PlanView.foundingCopy.contains("for as long as this account stays active and we offer the service")
    )
  }

  func testDismissalPersistsPerFamily() throws {
    let suite = "FoundingBannerTests-\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let store = FoundingBannerDismissals(defaults: defaults)
    XCTAssertFalse(store.isDismissed(familyUnitId: "fam-1"))
    store.dismiss(familyUnitId: "fam-1")
    XCTAssertTrue(FoundingBannerDismissals(defaults: defaults).isDismissed(familyUnitId: "fam-1"))
    XCTAssertFalse(store.isDismissed(familyUnitId: "fam-2"))
  }

  private func isolatedDismissals() throws -> (FoundingBannerDismissals, cleanup: () -> Void) {
    let suite = "FoundingBannerTests-\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    return (FoundingBannerDismissals(defaults: defaults), { defaults.removePersistentDomain(forName: suite) })
  }

  func testSessionDismissalOfThisFamilyHidesBanner() throws {
    let (dismissals, cleanup) = try isolatedDismissals()
    defer { cleanup() }
    XCTAssertFalse(FoundingBanner.isVisible(
      subscription: subscription(.founding), dismissals: dismissals, sessionDismissed: ["fam-1"]))
  }

  func testSessionDismissalOfAnotherFamilyDoesNotHideBanner() throws {
    let (dismissals, cleanup) = try isolatedDismissals()
    defer { cleanup() }
    XCTAssertTrue(FoundingBanner.isVisible(
      subscription: subscription(.founding), dismissals: dismissals, sessionDismissed: ["fam-2"]))
  }

  func testPersistedDismissalHidesBannerAfterRelaunch() throws {
    let (dismissals, cleanup) = try isolatedDismissals()
    defer { cleanup() }
    dismissals.dismiss(familyUnitId: "fam-1")
    XCTAssertFalse(FoundingBanner.isVisible(
      subscription: subscription(.founding), dismissals: dismissals, sessionDismissed: []))
    XCTAssertTrue(FoundingBanner.isVisible(
      subscription: subscription(.founding, family: "fam-2"), dismissals: dismissals, sessionDismissed: []))
  }

  func testNilSubscriptionNeverShowsBanner() throws {
    let (dismissals, cleanup) = try isolatedDismissals()
    defer { cleanup() }
    XCTAssertFalse(FoundingBanner.isVisible(subscription: nil, dismissals: dismissals, sessionDismissed: []))
  }
}
