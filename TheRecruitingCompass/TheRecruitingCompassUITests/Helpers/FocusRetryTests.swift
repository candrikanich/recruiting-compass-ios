import XCTest

/// Pure retry-loop checks for `FocusRetry`; no app launch, so no backend is touched.
final class FocusRetryTests: XCTestCase {
  func testRetriesTheTapUntilFocusIsReported() {
    var taps = 0
    let focused = FocusRetry.run(attempts: 3, tap: { taps += 1 }, isFocused: { taps == 2 })
    XCTAssertTrue(focused)
    XCTAssertEqual(taps, 2)
  }

  func testStopsTappingOnceFocused() {
    var taps = 0
    _ = FocusRetry.run(attempts: 3, tap: { taps += 1 }, isFocused: { true })
    XCTAssertEqual(taps, 1)
  }

  func testReportsFailureAfterExhaustingAttempts() {
    var taps = 0
    let focused = FocusRetry.run(attempts: 3, tap: { taps += 1 }, isFocused: { false })
    XCTAssertFalse(focused)
    XCTAssertEqual(taps, 3)
  }

  func testDefaultAttemptsKeepsTheRetryThatIssue864Needs() {
    XCTAssertEqual(FocusRetry.defaultAttempts, 3)
  }
}
