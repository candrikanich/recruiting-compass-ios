import SwiftUI
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class MotionMicroInteractionTests: XCTestCase {
  nonisolated deinit {}

  // MARK: - HoldProgress

  func test_hold_fillsAtOneOverHoldDuration_andCompletesOnce() {
    var hold = HoldProgress()
    hold.begin()
    XCTAssertFalse(hold.tick(delta: 0.6))
    XCTAssertEqual(hold.value, 0.5, accuracy: 0.001)
    XCTAssertTrue(hold.tick(delta: 0.6), "the tick that reaches 1 completes the hold")
    XCTAssertTrue(hold.isComplete)
    XCTAssertEqual(hold.value, 1)
    XCTAssertFalse(hold.tick(delta: 1), "completion fires once")
  }

  func test_hold_overshootingTick_clampsToOne() {
    var hold = HoldProgress()
    hold.begin()
    XCTAssertTrue(hold.tick(delta: 5))
    XCTAssertEqual(hold.value, 1)
  }

  func test_hold_earlyRelease_drainsThreeTimesFaster_andNeverCompletes() {
    var hold = HoldProgress()
    hold.begin()
    _ = hold.tick(delta: 0.6)
    hold.release()
    XCTAssertFalse(hold.tick(delta: 0.1))
    XCTAssertEqual(hold.value, 0.5 - 0.1 * 3 / 1.2, accuracy: 0.001)
    XCTAssertFalse(hold.tick(delta: 10))
    XCTAssertEqual(hold.value, 0, "drain stops at zero")
    XCTAssertFalse(hold.isComplete)
    XCTAssertFalse(hold.needsTicks)
  }

  func test_hold_beginAfterCompletion_isIgnored() {
    var hold = HoldProgress()
    hold.begin()
    _ = hold.tick(delta: 2)
    hold.begin()
    XCTAssertFalse(hold.isHolding)
    hold.reset()
    hold.begin()
    XCTAssertTrue(hold.isHolding)
  }

  func test_hold_ignoresNonPositiveDelta() {
    var hold = HoldProgress()
    hold.begin()
    XCTAssertFalse(hold.tick(delta: 0))
    XCTAssertFalse(hold.tick(delta: -1))
    XCTAssertEqual(hold.value, 0)
  }

  // MARK: - AsyncButton progress

  func test_progress_clampsAndTreatsNaNAsZero() {
    XCTAssertNil(AsyncButtonProgress.clamped(nil))
    XCTAssertEqual(AsyncButtonProgress.clamped(-0.3), 0)
    XCTAssertEqual(AsyncButtonProgress.clamped(1.7), 1)
    XCTAssertEqual(AsyncButtonProgress.clamped(0.42), 0.42)
    XCTAssertEqual(AsyncButtonProgress.clamped(.nan), 0)
    XCTAssertEqual(AsyncButtonProgress.percent(0.404), 40)
  }

  func test_progress_onlyAFullRunCelebrates() {
    XCTAssertTrue(AsyncButtonProgress.celebrates(peak: 1))
    XCTAssertFalse(AsyncButtonProgress.celebrates(peak: 0.4))
    XCTAssertFalse(AsyncButtonProgress.celebrates(peak: nil))
  }

  private func button(isLoading: Bool, progress: Double?) -> AsyncButton {
    AsyncButton(title: "Upload", loadingTitle: "Uploading", isLoading: isLoading, progress: progress, action: {})
  }

  func test_button_withProgressWhileLoading_isATrack_speakingPercent() {
    let sut = button(isLoading: true, progress: 0.4)
    XCTAssertTrue(sut.showsTrack)
    XCTAssertEqual(sut.accessibilityLabel, "Uploading")
    XCTAssertEqual(sut.accessibilityValueText, "40 percent")
  }

  func test_button_outOfRangeProgress_speaksClampedPercent() {
    XCTAssertEqual(button(isLoading: true, progress: 3).accessibilityValueText, "100 percent")
    XCTAssertEqual(button(isLoading: true, progress: -2).accessibilityValueText, "0 percent")
  }

  func test_button_withoutProgress_staysIndeterminate() {
    let sut = button(isLoading: true, progress: nil)
    XCTAssertFalse(sut.showsTrack)
    XCTAssertEqual(sut.accessibilityValueText, "")
  }

  func test_button_notLoading_ignoresProgress() {
    let sut = button(isLoading: false, progress: 0.4)
    XCTAssertFalse(sut.showsTrack)
    XCTAssertEqual(sut.accessibilityValueText, "")
  }

  // MARK: - Pill glide

  func test_pill_edgesCoverTheSelectedSegment() {
    XCTAssertEqual(PillGlide.edges(index: 0, count: 2), PillGlide.Edges(leading: 0, trailing: 0.5))
    XCTAssertEqual(PillGlide.edges(index: 1, count: 2), PillGlide.Edges(leading: 0.5, trailing: 1))
    XCTAssertEqual(PillGlide.edges(index: 9, count: 2).trailing, 1, "out-of-range index clamps")
  }

  func test_pill_leadingEdgeOfTheMoveGoesFirst() {
    let right = PillGlide.delays(from: 0, to: 1)
    XCTAssertEqual(right.trailing, 0, "moving right: the trailing edge leads")
    XCTAssertEqual(right.leading, PillGlide.catchUpDelay)
    let left = PillGlide.delays(from: 1, to: 0)
    XCTAssertEqual(left.leading, 0, "moving left: the leading edge leads")
    XCTAssertEqual(left.trailing, PillGlide.catchUpDelay)
  }

  // MARK: - Sweep mask and reveal

  func test_sweepMask_startsHidden_endsShown_andNeverDecreases() {
    for reveals in [true, false] {
      for progress in stride(from: -0.5, through: 1.5, by: 0.1) {
        let locations = SweepMask.stops(progress: progress, reveals: reveals).map(\.location)
        XCTAssertEqual(locations, locations.sorted(), "progress \(progress)")
        XCTAssertTrue(locations.allSatisfy { (0...1).contains($0) })
      }
    }
    let start = SweepMask.stops(progress: 0, reveals: true)
    XCTAssertEqual(start[1].location, 0)
    XCTAssertEqual(start[2].location, 0, "nothing is revealed at progress 0")
    let end = SweepMask.stops(progress: 1, reveals: true)
    XCTAssertEqual(end[1].location, 1, "everything is revealed at progress 1")
  }

  func test_sweepMask_skeletonIsTheInverseOfContent() {
    let content = SweepMask.stops(progress: 0.5, reveals: true)
    let skeleton = SweepMask.stops(progress: 0.5, reveals: false)
    XCTAssertEqual(content.map(\.location), skeleton.map(\.location))
    XCTAssertEqual(content[0].color, .black)
    XCTAssertEqual(skeleton[0].color, .clear)
  }

  func test_reveal_onlyLoadingToLoadedStartsTheSweep() {
    XCTAssertEqual(RevealPhase.next(after: .loading, isLoading: false), .revealing)
    XCTAssertEqual(RevealPhase.next(after: .done, isLoading: false), .done, "no sweep without a load")
    XCTAssertEqual(RevealPhase.next(after: .done, isLoading: true), .loading)
    XCTAssertEqual(RevealPhase.next(after: .revealing, isLoading: true), .loading, "reload mid-sweep restarts")
    XCTAssertEqual(RevealPhase.next(after: .revealing, isLoading: false), .revealing)
  }

  // MARK: - Shimmer

  func test_shimmer_sweepsOnlyWhenMotionIsAllowed() {
    XCTAssertFalse(ShimmerModifier.sweeps(reduceMotion: true))
    XCTAssertTrue(ShimmerModifier.sweeps(reduceMotion: false))
  }

  func test_shimmer_highlightTravelsOffscreenToOffscreen() {
    let start = ShimmerModifier.highlightCenter(at: 0)
    let end = ShimmerModifier.highlightCenter(at: ShimmerModifier.sweepDuration * 0.999)
    XCTAssertEqual(start, -ShimmerModifier.halfBand, accuracy: 0.001)
    XCTAssertEqual(end, 1 + ShimmerModifier.halfBand, accuracy: 0.01)
    let locations = ShimmerModifier.highlightStops(center: start).map(\.location)
    XCTAssertEqual(locations, locations.sorted())
  }
}
