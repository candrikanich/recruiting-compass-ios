import SwiftUI

/// Shared animation tokens. Micro-interactions stay between 150 and 300 ms so motion never makes the user wait.
/// Always resolve through `Motion.animation(_:reduceMotion:)` or `withMotion` so Reduce Motion is honoured.
enum Motion {
  /// Press-down and release feedback on tappable surfaces.
  static let press: Animation = .spring(duration: 0.15, bounce: 0.2)
  /// Confirmation pulses such as a completed checkbox or a toggled star.
  static let pulse: Animation = .spring(duration: 0.3, bounce: 0.35)
  /// Expand and collapse of in-place detail.
  static let expand: Animation = .spring(duration: 0.25, bounce: 0.05)
  /// Content appearing, such as a success message wiping in.
  static let reveal: Animation = .easeOut(duration: 0.3)

  /// Motion that follows the user's Reduce Motion setting: no animation at all when it is on.
  static func animation(_ animation: Animation, reduceMotion: Bool) -> Animation? {
    reduceMotion ? nil : animation
  }

  /// `withAnimation` that resolves to an instant state change when Reduce Motion is on.
  @discardableResult
  static func withMotion<Result>(
    _ animation: Animation,
    reduceMotion: Bool,
    _ body: () throws -> Result
  ) rethrows -> Result {
    try withAnimation(Self.animation(animation, reduceMotion: reduceMotion), body)
  }
}
