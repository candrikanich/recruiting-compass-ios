import XCTest

@testable import TheRecruitingCompass

final class PushSettleTests: XCTestCase {
  func testLoadedContentIsHeldWhileThePushIsStillRunning() {
    XCTAssertNil(PushSettle.gate("Ashland University", isSettled: false))
  }

  func testLoadedContentShowsOnceThePushHasSettled() {
    XCTAssertEqual(PushSettle.gate("Ashland University", isSettled: true), "Ashland University")
  }

  func testMissingContentStaysMissingAfterThePushSettles() {
    XCTAssertNil(PushSettle.gate(String?.none, isSettled: true))
  }

  /// Long enough to outlast the zoom push (about 0.25 s), short enough that a fast load barely waits.
  func testHoldCoversTheZoomWithoutMakingFastLoadsWait() {
    XCTAssertGreaterThanOrEqual(PushSettle.duration, .milliseconds(300))
    XCTAssertLessThanOrEqual(PushSettle.duration, .milliseconds(500))
  }
}
