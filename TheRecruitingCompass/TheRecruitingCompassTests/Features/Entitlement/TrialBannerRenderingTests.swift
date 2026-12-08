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
}
