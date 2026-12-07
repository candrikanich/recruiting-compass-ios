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
}
