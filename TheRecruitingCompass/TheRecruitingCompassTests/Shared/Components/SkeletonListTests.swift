import SwiftUI
import XCTest
@testable import TheRecruitingCompass

private struct EmptyMarker: View { var body: some View { Color.clear } }
private struct FailureMarker: View { var body: some View { Color.clear } }
private struct ContentMarker: View { var body: some View { Color.clear } }

@MainActor
final class SkeletonListTests: XCTestCase {
  nonisolated deinit {}

  // MARK: - Helpers

  /// Follows `_ConditionalContent` branches down to the concrete view a `@ViewBuilder` switch picked.
  private func resolvedLeaf(of view: Any) -> Any {
    var current = view
    while String(describing: type(of: current)).hasPrefix("_ConditionalContent"),
          let storage = Mirror(reflecting: current).children.first?.value,
          let branch = Mirror(reflecting: storage).children.first?.value {
      current = branch
    }
    return current
  }

  private func loadableLeaf(
    phase: LoadablePhase,
    skeleton: SkeletonListView? = nil
  ) -> Any {
    let sut = LoadableContent(
      phase: phase,
      skeleton: skeleton,
      empty: { EmptyMarker() },
      failure: { FailureMarker() },
      content: { ContentMarker() }
    )
    return resolvedLeaf(of: sut.body)
  }

  // MARK: - Reduce Motion and placeholder colour (values)

  func test_shimmer_stopsUnderReduceMotion() {
    XCTAssertNil(ShimmerModifier.pulse(reduceMotion: true))
    XCTAssertNotNil(ShimmerModifier.pulse(reduceMotion: false))
  }

  /// Opacity the shimmer dims to; pinned to `ShimmerModifier.body` by `SkeletonSourceGuardTests`.
  private let dimmestShimmerOpacity = 0.4

  /// Visible against the page at the dimmest pulse, yet quieter than the content it stands in for
  /// (`slate100` is a near-white disc in dark mode, ~3.5:1).
  func test_avatarFill_isVisibleButQuiet_inBothThemes_atTheDimmestPulse() {
    for style in [UIUserInterfaceStyle.light, .dark] {
      let ratio = Self.contrast(of: SkeletonListView.avatarFill, over: Color.Surface.background,
                                shimmerOpacity: dimmestShimmerOpacity, style: style)
      let theme = style == .dark ? "dark" : "light"
      XCTAssertGreaterThanOrEqual(ratio, 1.1, "avatar placeholder vanishes in \(theme)")
      XCTAssertLessThanOrEqual(ratio, 2, "avatar placeholder shouts in \(theme)")
    }
  }

  /// WCAG contrast of `fill` against `background` after the shimmer's `opacity` is applied to the whole row.
  private static func contrast(of fill: Color, over background: Color, shimmerOpacity: Double,
                               style: UIUserInterfaceStyle) -> Double {
    let traits = UITraitCollection(userInterfaceStyle: style)
    func rgba(_ color: Color) -> [Double] {
      var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
      UIColor(color).resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
      return [red, green, blue, alpha].map(Double.init)
    }
    let page = rgba(background)
    let paint = rgba(fill)
    let channels = (0..<3).map { channel -> Double in
      let filled = page[channel] * (1 - paint[3]) + paint[channel] * paint[3]
      return page[channel] * (1 - shimmerOpacity) + filled * shimmerOpacity
    }
    func luminance(_ rgb: [Double]) -> Double {
      let linear = rgb.map { $0 <= 0.03928 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
      return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
    let (light, dark) = (max(luminance(channels), luminance(page)), min(luminance(channels), luminance(page)))
    return (light + 0.05) / (dark + 0.05)
  }

  // MARK: - LoadableContent phases

  func test_loadableContent_loadingWithSkeleton_showsSkeleton() {
    let leaf = loadableLeaf(phase: .loading, skeleton: SkeletonListView(label: "Loading coaches"))
    let skeleton = leaf as? SkeletonListView
    XCTAssertNotNil(skeleton, "expected SkeletonListView, got \(type(of: leaf))")
    XCTAssertEqual(skeleton?.label, "Loading coaches")
  }

  func test_loadableContent_loadingWithoutSkeleton_keepsSpinner() {
    XCTAssertTrue(loadableLeaf(phase: .loading) is LoadingStateView)
  }

  func test_loadableContent_failed_neverShowsSkeleton() {
    let leaf = loadableLeaf(phase: .failed("boom"), skeleton: SkeletonListView(label: "Loading x"))
    XCTAssertTrue(leaf is FailureMarker, "got \(type(of: leaf))")
  }

  func test_loadableContent_empty_neverShowsSkeleton() {
    let leaf = loadableLeaf(phase: .empty, skeleton: SkeletonListView(label: "Loading x"))
    XCTAssertTrue(leaf is EmptyMarker, "got \(type(of: leaf))")
  }

  func test_loadableContent_populated_neverShowsSkeleton() {
    let leaf = loadableLeaf(phase: .populated, skeleton: SkeletonListView(label: "Loading x"))
    XCTAssertTrue(leaf is ContentMarker, "got \(type(of: leaf))")
  }
}
