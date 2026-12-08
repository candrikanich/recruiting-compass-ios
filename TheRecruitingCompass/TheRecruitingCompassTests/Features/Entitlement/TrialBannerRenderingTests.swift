import SwiftUI
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class TrialBannerRenderingTests: XCTestCase {
  private func height(of view: some View) throws -> CGFloat {
    let renderer = ImageRenderer(content: view.frame(width: 390))
    renderer.scale = 1
    return try XCTUnwrap(renderer.uiImage).size.height
  }

  func test_banner_hasTappableSeePlanButton() throws {
    // Message line plus a 44pt-minimum button; the message alone is under 50pt.
    XCTAssertGreaterThanOrEqual(try height(of: TrialBannerContent(daysLeft: 5)), 70)
  }

  func test_planSheet_presentsPlanView() {
    let body = String(describing: type(of: PlanSheet(onDone: {}).body))
    XCTAssertTrue(body.contains("PlanView"), body)
  }

  func test_banner_seePlanIsAButton() {
    let content = String(describing: TrialBannerContent.Body.self)
    XCTAssertTrue(content.contains("Button<"), content)
  }

  func test_banner_presentsPlanSheet() {
    let presenter = String(describing: TrialBannerPresenter.Body.self)
    XCTAssertTrue(presenter.contains("PlanSheet"), presenter)
  }

  func test_planSheet_isAttachedOutsideTheBannerConditional() {
    // The sheet modifier wraps the container; inside the `if` the body would be an Optional of the modified view.
    let presenter = String(describing: TrialBannerPresenter.Body.self)
    XCTAssertTrue(presenter.hasPrefix("ModifiedContent<"), presenter)
  }

  func test_banner_tapOpensPlan() throws {
    let plan = PlanPresentation()
    let presenter = TrialBannerPresenter(daysLeft: 5, plan: plan)
    let content = try XCTUnwrap(Self.find(TrialBannerContent.self, in: presenter.body))
    XCTAssertEqual(content.daysLeft, 5)
    XCTAssertFalse(plan.isShowing)
    content.onSeePlan()
    XCTAssertTrue(plan.isShowing)
  }

  func test_noBanner_whenNoTrialDays() {
    let presenter = TrialBannerPresenter(daysLeft: nil)
    XCTAssertNil(Self.find(TrialBannerContent.self, in: presenter.body))
  }

  // MARK: - TrialBanner reads the store

  private func storeLoaded(with subscription: FamilySubscription, countdownVisible: Bool) async -> EntitlementStore {
    let mock = MockEntitlementService()
    mock.subscription = subscription
    mock.countdownVisible = countdownVisible
    let store = EntitlementStore(service: mock)
    await store.load(familyUnitId: subscription.familyUnitId)
    return store
  }

  /// An empty view renders no image, so a hidden banner measures 0.
  private func bannerHeight(_ store: EntitlementStore) -> CGFloat {
    let renderer = ImageRenderer(content: TrialBanner().environment(store).frame(width: 390))
    renderer.scale = 1
    return renderer.uiImage?.size.height ?? 0
  }

  func test_trialBanner_showsForTrialInItsLastWeek() async {
    let store = await storeLoaded(with: .trialing(daysLeft: 3), countdownVisible: true)
    XCTAssertGreaterThan(bannerHeight(store), 40)
  }

  func test_trialBanner_hiddenWhileCountdownHeld() async {
    let store = await storeLoaded(with: .trialing(daysLeft: 3), countdownVisible: false)
    XCTAssertEqual(bannerHeight(store), 0)
  }

  func test_trialBanner_neverShownToFoundingFamily() async {
    let founding = FamilySubscription(
      familyUnitId: "fam-1", status: .founding, source: "founding", trialEndsAt: nil, currentPeriodEnd: nil
    )
    let store = await storeLoaded(with: founding, countdownVisible: true)
    XCTAssertEqual(bannerHeight(store), 0)
  }

  private static func find<T>(_ type: T.Type, in value: Any) -> T? {
    if let match = value as? T { return match }
    for child in Mirror(reflecting: value).children {
      if let match = find(type, in: child.value) { return match }
    }
    return nil
  }
}
