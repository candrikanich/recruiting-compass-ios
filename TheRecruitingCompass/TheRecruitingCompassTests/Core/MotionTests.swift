import SwiftUI
import XCTest

@testable import TheRecruitingCompass

final class MotionTests: XCTestCase {
  func testAnimationIsDroppedWhenReduceMotionIsOn() {
    for token in [Motion.press, Motion.pulse, Motion.expand, Motion.reveal] {
      XCTAssertNil(Motion.animation(token, reduceMotion: true))
    }
  }

  func testAnimationIsKeptWhenReduceMotionIsOff() {
    for token in [Motion.press, Motion.pulse, Motion.expand, Motion.reveal] {
      XCTAssertNotNil(Motion.animation(token, reduceMotion: false))
    }
  }

  func testWithMotionAlwaysRunsBodyAndReturnsItsResult() {
    XCTAssertEqual(Motion.withMotion(Motion.expand, reduceMotion: true) { 7 }, 7)
    XCTAssertEqual(Motion.withMotion(Motion.expand, reduceMotion: false) { 9 }, 9)
  }
}
