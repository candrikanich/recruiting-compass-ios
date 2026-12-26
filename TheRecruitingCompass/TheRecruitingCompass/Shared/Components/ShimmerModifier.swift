import SwiftUI

/// Sweeping highlight for skeleton placeholders: a brighter band travels leading to trailing across the dimmed
/// placeholder. Under Reduce Motion the placeholder stays still at its resting opacity.
/// Apply to the placeholder container, not each bar.
struct ShimmerModifier: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Opacity of the placeholder away from the highlight.
  static let restingOpacity = 0.45
  static let sweepDuration: Double = 1.3
  /// Half the highlight's width, as a fraction of the container.
  static let halfBand = 0.25

  /// The sweep only runs when motion is allowed.
  static func sweeps(reduceMotion: Bool) -> Bool {
    !reduceMotion
  }

  /// Highlight centre as a fraction of the container width at `time`; starts and ends fully off-screen
  /// so the loop restarts invisibly.
  static func highlightCenter(at time: TimeInterval) -> Double {
    let cycle = (time / sweepDuration).truncatingRemainder(dividingBy: 1)
    return -halfBand + cycle * (1 + 2 * halfBand)
  }

  static func highlightStops(center: Double) -> [Gradient.Stop] {
    func at(_ location: Double) -> Double { min(max(location, 0), 1) }
    return [
      .init(color: .clear, location: at(center - halfBand)),
      .init(color: .black, location: at(center)),
      .init(color: .clear, location: at(center + halfBand))
    ]
  }

  func body(content: Content) -> some View {
    if Self.sweeps(reduceMotion: reduceMotion) {
      TimelineView(.animation) { timeline in
        let center = Self.highlightCenter(at: timeline.date.timeIntervalSinceReferenceDate)
        content
          .opacity(Self.restingOpacity)
          .overlay {
            content.mask(
              LinearGradient(stops: Self.highlightStops(center: center), startPoint: .leading, endPoint: .trailing)
            )
          }
      }
    } else {
      content.opacity(Self.restingOpacity)
    }
  }
}

extension View {
  func shimmer() -> some View {
    modifier(ShimmerModifier())
  }
}
