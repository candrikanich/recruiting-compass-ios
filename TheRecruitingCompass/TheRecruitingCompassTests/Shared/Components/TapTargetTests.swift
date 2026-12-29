import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// #259: small buttons must respond over at least 44x44pt.
@MainActor
final class TapTargetTests: XCTestCase {
  nonisolated deinit {}

  private func size(_ view: some View) -> CGSize {
    UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 390, height: 800))
  }

  private func assertTappable(_ view: some View, file: StaticString = #filePath, line: UInt = #line) {
    let size = size(view)
    XCTAssertGreaterThanOrEqual(size.width, 44, file: file, line: line)
    XCTAssertGreaterThanOrEqual(size.height, 44, file: file, line: line)
  }

  func testEveryLook_isAtLeast44Points() {
    assertTappable(Button("x") {}.buttonStyle(.tapTarget))
    assertTappable(Button("x") {}.buttonStyle(.plainTapTarget))
    assertTappable(Button("Copy") {}.font(.brand(.caption)).buttonStyle(.borderedTapTarget))
  }

  func testFilterChip_isAtLeast44Points() {
    assertTappable(FilterChip(label: "D1") {})
    assertTappable(FilterChip(label: "D1", style: .filled) {})
  }

  func testTermsCheckbox_givesTheCheckboxAndTheLinksTheirOwn44PointRows() {
    let checkbox = TermsCheckbox(isChecked: .constant(false), onTermsPressed: {}, onPrivacyPressed: {})
    XCTAssertGreaterThanOrEqual(size(checkbox).height, 88)
  }

  // MARK: - Scatter chart points

  func testScatterTap_picksTheNearestPointWithinReach() {
    let positions = [CGPoint(x: 100, y: 100), CGPoint(x: 112, y: 100)]
    XCTAssertEqual(ScatterChartView.nearestIndex(to: CGPoint(x: 104, y: 100), in: positions), 0)
    XCTAssertEqual(ScatterChartView.nearestIndex(to: CGPoint(x: 109, y: 100), in: positions), 1)
    XCTAssertEqual(ScatterChartView.nearestIndex(to: CGPoint(x: 100, y: 80), in: positions), 0)
    XCTAssertNil(ScatterChartView.nearestIndex(to: CGPoint(x: 100, y: 70), in: positions))
    XCTAssertNil(ScatterChartView.nearestIndex(to: .zero, in: []))
  }
}
