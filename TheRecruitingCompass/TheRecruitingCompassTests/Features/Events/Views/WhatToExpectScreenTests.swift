import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The guide on the real event screen, found and opened the way VoiceOver would.
final class WhatToExpectScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let events = MockEventsService()
  private let general = "See how the day might go"
  private let baseball = "See how a baseball event might go"

  private func screen(type: String = "showcase", sport: String?) -> some View {
    events.stubbedFetchedEvent = .demo(name: "Demo Event", startDate: "2099-06-12", type: type, familyUnitId: "f1")
    events.stubbedSport = sport
    return NavigationStack {
      EventDetailView(
        eventId: "e1", eventsService: events, stepsService: MockEventStepsService(), familyManager: family,
        authManager: mockAuth)
    }
  }

  func test_guide_opensToTheAthletesSport_atTheLargestTextSize() async throws {
    for (sport, prompt, part) in [
      ("Baseball", baseball, "60-yard dash"), ("Swimming", general, "There may be races, matches or scrimmages")
    ] {
      let window = host(screen(sport: sport).environment(\.dynamicTypeSize, .accessibility5))
      defer { window.isHidden = true }
      window.frame.size.height = 12_000
      let closed = await reachable(in: window) { $0.contains(prompt) }
      XCTAssertTrue(closed.contains(prompt), "\(sport): \(closed)")
      XCTAssertTrue(closed.contains { $0.contains("Every event runs a little differently") }, "\(sport): \(closed)")
      XCTAssertFalse(closed.contains { $0.contains(part) }, "\(sport): \(closed)")

      let button = try XCTUnwrap(VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == prompt })
      XCTAssertEqual(button.accessibilityValue, "Collapsed")
      XCTAssertGreaterThanOrEqual(button.accessibilityFrame.height, 44)
      XCTAssertTrue(button.accessibilityActivate())
      let open = await reachable(in: window) { $0.contains { $0.contains(part) } }
      XCTAssertTrue(open.contains { $0.contains(part) }, "\(sport): \(open)")
      let opened = VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == prompt }
      XCTAssertEqual(opened?.accessibilityValue, "Expanded")
    }
  }

  func test_aGame_hasNoGuide() async {
    let window = host(screen(type: "game", sport: "Baseball"))
    defer { window.isHidden = true }
    window.frame.size.height = 3000
    let labels = await reachable(in: window) { $0.contains { $0.contains("Add metric") } }
    XCTAssertTrue(labels.contains { $0.contains("Demo Event") }, "\(labels)")
    XCTAssertFalse(labels.contains { $0.contains("might go") }, "\(labels)")
  }

  private func loading(during lookup: @escaping () async throws -> Void) -> EventDetailViewModel {
    events.stubbedFetchedEvent = .demo(name: "Demo Event", startDate: "2099-06-12", type: "camp", familyUnitId: "f1")
    events.stubbedSport = "Baseball"
    events.duringFetchSport = lookup
    return EventDetailViewModel(
      eventsService: events, stepsService: MockEventStepsService(), familyManager: family, authManager: mockAuth,
      eventId: "e1")
  }

  func test_guide_waitsForTheSport_soTheGeneralOneNeverShowsFirst() async {
    let gate = makeGate()
    let viewModel = loading { await gate.wait() }
    let load = Task { await viewModel.loadAll() }
    let isLookingUp = await gate.untilEntered()
    XCTAssertTrue(isLookingUp)
    XCTAssertNotNil(viewModel.event)
    XCTAssertNil(viewModel.whatToExpect)
    gate.open()
    await load.value
    XCTAssertEqual(viewModel.whatToExpect?.sport, "Baseball")
  }

  func test_failedSportLookup_givesTheGeneralGuide() async {
    let viewModel = loading { throw URLError(.notConnectedToInternet) }
    await viewModel.loadAll()
    XCTAssertNotNil(viewModel.whatToExpect)
    XCTAssertNil(viewModel.whatToExpect?.sport)
  }
}
