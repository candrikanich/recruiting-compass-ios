import SwiftUI

/// Instant pressed feedback for tappable cards: a slight shrink, or a dim when Reduce Motion is on.
struct PressableCardStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
      .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
      .animation(Motion.animation(Motion.press, reduceMotion: reduceMotion), value: configuration.isPressed)
  }
}

extension ButtonStyle where Self == PressableCardStyle {
  static var pressableCard: PressableCardStyle { PressableCardStyle() }
}
