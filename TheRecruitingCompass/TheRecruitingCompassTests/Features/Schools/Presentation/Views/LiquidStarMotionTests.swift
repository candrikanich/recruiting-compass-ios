import XCTest
import SwiftUI
@testable import TheRecruitingCompass

@MainActor
final class LiquidStarMotionTests: XCTestCase {
  nonisolated deinit {}

  func testFillLevel_FollowsIsFavorite() {
    XCTAssertEqual(LiquidStarMotion.fillLevel(isFavorite: true), 1)
    XCTAssertEqual(LiquidStarMotion.fillLevel(isFavorite: false), 0)
  }

  func testFillAnimation_ReduceMotionIsInstant() {
    XCTAssertNil(LiquidStarMotion.fillAnimation(toFavorite: true, reduceMotion: true))
    XCTAssertNil(LiquidStarMotion.fillAnimation(toFavorite: false, reduceMotion: true))
  }

  func testFillAnimation_RisingAndDrainingDiffer() {
    let rise = LiquidStarMotion.fillAnimation(toFavorite: true, reduceMotion: false)
    let drain = LiquidStarMotion.fillAnimation(toFavorite: false, reduceMotion: false)
    XCTAssertNotNil(rise)
    XCTAssertNotNil(drain)
    XCTAssertNotEqual(rise, drain)
  }

  func testFlourish_OnlyWhenFillingWithMotionAllowed() {
    XCTAssertTrue(LiquidStarMotion.playsFillFlourish(nowFavorite: true, reduceMotion: false))
    XCTAssertFalse(LiquidStarMotion.playsFillFlourish(nowFavorite: true, reduceMotion: true))
    XCTAssertFalse(LiquidStarMotion.playsFillFlourish(nowFavorite: false, reduceMotion: false))
    XCTAssertFalse(LiquidStarMotion.playsFillFlourish(nowFavorite: false, reduceMotion: true))
  }

  func testSlosh_DampsToRest() {
    let angles = LiquidStarMotion.sloshAngles
    XCTAssertEqual(angles.last, 0)
    XCTAssertEqual(angles.map(abs), angles.map(abs).sorted(by: >))
  }

  func testLiquidSurface_LevelIsAnimatableAndMovesSurface() {
    var surface = LiquidSurface(level: 0, wavePhase: 0)
    surface.animatableData = 1
    XCTAssertEqual(surface.level, 1)
    let rect = CGRect(x: 0, y: 0, width: 48, height: 48)
    let empty = LiquidSurface(level: 0, wavePhase: 0).path(in: rect).boundingRect.minY
    let full = LiquidSurface(level: 1, wavePhase: 0).path(in: rect).boundingRect.minY
    XCTAssertGreaterThan(empty, 43)
    XCTAssertLessThan(full, 3)
  }

  func testIconSize_ClampsInsideTapTarget() {
    XCTAssertEqual(LiquidStarMotion.iconSize(scaled: 24), 24)
    XCTAssertEqual(LiquidStarMotion.iconSize(scaled: 80), LiquidStarMotion.maxIconSize)
    XCTAssertLessThanOrEqual(LiquidStarMotion.maxIconSize, 44)
  }
}
