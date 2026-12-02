import SwiftUI

/// Opacity pulse for skeleton placeholders. No-ops into a static fade when
/// Reduce Motion is on. Apply to the placeholder container, not each bar.
struct ShimmerModifier: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isAnimating = false

  /// The pulse runs only when the user has not asked for reduced motion.
  static func pulses(reduceMotion: Bool) -> Bool { !reduceMotion }

  func body(content: Content) -> some View {
    content
      .opacity(isAnimating ? 0.4 : 0.8)
      .animation(
        Self.pulses(reduceMotion: reduceMotion) ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : nil,
        value: isAnimating
      )
      .onAppear {
        if Self.pulses(reduceMotion: reduceMotion) {
          isAnimating = true
        }
      }
  }
}

extension View {
  func shimmer() -> some View {
    modifier(ShimmerModifier())
  }
}
