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
    XCTAssertFalse(plan.isShowing)
    content.onSeePlan()
    XCTAssertTrue(plan.isShowing)
  }

  func test_noBanner_whenNoTrialDays() {
    let presenter = TrialBannerPresenter(daysLeft: nil)
    XCTAssertNil(Self.find(TrialBannerContent.self, in: presenter.body))
  }

  private static func find<T>(_ type: T.Type, in value: Any) -> T? {
    if let match = value as? T { return match }
    for child in Mirror(reflecting: value).children {
      if let match = find(type, in: child.value) { return match }
    }
    return nil
  }
}
