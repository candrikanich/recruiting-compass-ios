import SwiftUI

extension View {
  /// Cross-fades an SF Symbol when `value` changes and gives it one short bounce. Reduce Motion swaps it instantly.
  func symbolSwap<Value: Equatable>(on value: Value, bounce: Bool = true) -> some View {
    modifier(SymbolSwapModifier(value: value, bounce: bounce))
  }
}

private struct SymbolSwapModifier<Value: Equatable>: ViewModifier {
  let value: Value
  let bounce: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
      // A constant trigger never fires the effect, which is how Reduce Motion opts out of the bounce.
      .symbolEffect(.bounce, options: .nonRepeating, value: bounce && !reduceMotion ? value : nil)
      .animation(Motion.animation(Motion.pulse, reduceMotion: reduceMotion), value: value)
  }
}
