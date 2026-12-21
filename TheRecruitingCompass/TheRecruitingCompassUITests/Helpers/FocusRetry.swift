import XCTest

/// Taps until the field reports keyboard focus. A single tap right after a screen settles (or right after
/// the previous field was typed into) can land before focus moves, and `typeText` then fails with
/// "Neither element nor any descendant has keyboard focus" (nightly 2026-12-19, #846).
enum FocusRetry {
  static let defaultAttempts = 3

  /// Taps and re-checks up to `attempts` times; returns whether focus was ever reported.
  static func run(attempts: Int, tap: () -> Void, isFocused: () -> Bool) -> Bool {
    for _ in 0..<attempts {
      tap()
      if isFocused() { return true }
    }
    return false
  }
}

extension XCUIElement {
  @discardableResult
  func tapUntilFocused(attempts: Int = FocusRetry.defaultAttempts, timeout: TimeInterval = 3) -> Bool {
    let hasFocus = NSPredicate(format: "hasKeyboardFocus == true")
    return FocusRetry.run(
      attempts: attempts,
      tap: { tap() },
      isFocused: {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hasFocus, object: self)], timeout: timeout)
          == .completed
      })
  }
}
