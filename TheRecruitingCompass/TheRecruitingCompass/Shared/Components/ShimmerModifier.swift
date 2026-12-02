import SwiftUI

/// Opacity pulse for skeleton placeholders. No-ops into a static fade when
/// Reduce Motion is on. Apply to the placeholder container, not each bar.
struct ShimmerModifier: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isAnimating = false

  /// The pulse animation; nil under Reduce Motion so the placeholder stays still.
  static func pulse(reduceMotion: Bool) -> Animation? {
    reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true)
  }

  func body(content: Content) -> some View {
    let pulse = Self.pulse(reduceMotion: reduceMotion)
    return content
      .opacity(isAnimating ? 0.4 : 0.8)
      .animation(pulse, value: isAnimating)
      .onAppear { isAnimating = pulse != nil }
  }
}

extension View {
  func shimmer() -> some View {
    modifier(ShimmerModifier())
  }
}
