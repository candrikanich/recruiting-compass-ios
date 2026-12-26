import SwiftUI

/// Holds a pushed detail screen's loaded content until the push transition has settled.
///
/// Building a full detail screen (a live map, long stacks) keeps the main thread busy for about half a
/// second. When that build lands mid-push, the navigation bar freezes half-transitioned: the previous
/// screen's toolbar buttons, a clipped title and no back button. Showing the light loading state until the
/// push finishes lets the bar settle first, so the heavy build happens on a screen that is already correct.
enum PushSettle {
  /// Outlasts the zoom push (about 0.25 s) with some margin.
  static let duration: Duration = .milliseconds(350)

  static func gate<Value>(_ value: Value?, isSettled: Bool) -> Value? {
    isSettled ? value : nil
  }
}

extension View {
  /// Sets `isSettled` once the push that showed this view has had time to finish.
  func onPushSettled(_ isSettled: Binding<Bool>) -> some View {
    task {
      guard !isSettled.wrappedValue,
            (try? await Task.sleep(for: PushSettle.duration)) != nil
      else { return }
      isSettled.wrappedValue = true
    }
  }
}
