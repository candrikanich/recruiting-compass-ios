import XCTest
@testable import TheRecruitingCompass

final class NextUpWidgetStateTests: XCTestCase {
  nonisolated deinit {}

  private let saved = Date(timeIntervalSince1970: 1_797_000_000)
  private let step = WidgetSnapshot.Step(
    title: "Reach out again", schoolName: "Ridgeline State", why: nil, action: "Log interaction",
    link: DeepLinkHandler.url(for: .logInteraction))

  private func snapshot(step: WidgetSnapshot.Step?, viewer: WidgetSnapshot.Viewer = .player) -> WidgetSnapshot {
    .nextUp(.init(step: step, then: "Task t", viewer: viewer, updatedAt: saved))
  }

  private func days(_ count: Double) -> Date { saved.addingTimeInterval(count * 86_400) }

  func test_aFreshSnapshot_showsItsStep_andOpensIt() {
    let state = NextUpWidgetState(snapshot(step: step), now: days(6.99))
    XCTAssertEqual(state, .step(step, then: "Task t", viewer: .player))
    XCTAssertEqual(state.link, step.link)
    XCTAssertNil(state.message)
  }

  func test_afterAWeek_theStepIsNoLongerShown() {
    for (age, shown) in [(7.0, 7), (8.5, 8)] {
      let state = NextUpWidgetState(snapshot(step: step, viewer: .parent(athleteFirstName: "Sam")), now: days(age))
      XCTAssertEqual(state, .needsRefresh(daysOld: shown))
      XCTAssertEqual(state.message?.detail, "Updated \(shown) days ago")
      XCTAssertEqual(state.heading, "Next up", "No name once the details are gone")
      XCTAssertNil(state.link)
    }
  }

  func test_nothingLeftToDo_opensTheTimeline() {
    let state = NextUpWidgetState(snapshot(step: nil), now: saved)
    XCTAssertEqual(state, .caughtUp(viewer: .player))
    XCTAssertEqual(state.link, DeepLinkHandler.url(for: .timeline))
  }

  func test_signedOutAndMissingSnapshots_onlyOpenTheApp() {
    let signedOut = NextUpWidgetState(.signedOut, now: saved)
    XCTAssertEqual(signedOut.message?.title, "Sign in to see your next step")
    XCTAssertNil(signedOut.link)
    let missing = NextUpWidgetState(nil, now: saved)
    XCTAssertEqual(missing, .needsRefresh(daysOld: nil))
    XCTAssertEqual(missing.message?.detail, "Open app")
    XCTAssertNil(missing.link)
  }

  func test_aParent_seesWhoseStepItIs() {
    for (name, heading) in [("Sam", "Next up for Sam"), (nil, "Next up for your athlete")] {
      XCTAssertEqual(
        NextUpWidgetState(snapshot(step: step, viewer: .parent(athleteFirstName: name)), now: saved).heading, heading)
    }
  }

  func test_itChangesByItself_whenTheStepGoesOutOfDate_thenDaily() {
    let saved = snapshot(step: step)
    XCTAssertEqual(NextUpWidgetState.nextChange(for: saved, after: days(0)), days(7))
    XCTAssertEqual(NextUpWidgetState.nextChange(for: saved, after: days(7)), days(8))
    XCTAssertEqual(NextUpWidgetState.nextChange(for: saved, after: days(8.5)), days(9))
    XCTAssertNil(NextUpWidgetState.nextChange(for: .signedOut, after: days(0)))
    XCTAssertNil(NextUpWidgetState.nextChange(for: nil, after: days(0)))
  }
}
