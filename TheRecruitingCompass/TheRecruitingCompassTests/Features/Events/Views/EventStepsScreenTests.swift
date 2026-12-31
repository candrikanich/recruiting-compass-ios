import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The steps on the real event screen, found and pressed the way VoiceOver would.
final class EventStepsScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let events = MockEventsService()
  private let steps = MockEventStepsService()
  private let firstStep = "Pick your target schools and draft coach invites"

  private func screen(family: FamilyManager, type: String = "camp") -> some View {
    events.stubbedFetchedEvent = .demo(
      name: "Demo Camp", startDate: "2099-06-12", createdAt: "2099-05-01T12:00:00Z", type: type, familyUnitId: "f1")
    return NavigationStack {
      EventDetailView(
        eventId: "e1", eventsService: events, stepsService: steps, familyManager: family, authManager: mockAuth)
    }
  }

  func test_athlete_marksAStepDone_atTheLargestTextSize() async throws {
    let window = host(
      screen(family: .athleteFixture(auth: mockAuth)).environment(\.dynamicTypeSize, .accessibility5))
    defer { window.isHidden = true }
    let label = "Mark done: \(firstStep)"
    let labels = await reachable(in: window) { $0.contains(label) }
    XCTAssertTrue(labels.contains(label), "\(labels)")
    XCTAssertTrue(labels.contains("Skip: \(firstStep)"), "\(labels)")

    let button = try XCTUnwrap(VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == label })
    XCTAssertGreaterThanOrEqual(button.accessibilityFrame.height, 44)
    XCTAssertTrue(button.accessibilityActivate())
    let after = await reachable(in: window) { $0.contains("Undo: \(self.firstStep)") }
    XCTAssertTrue(after.contains("Undo: \(firstStep)"), "\(after)")
    XCTAssertTrue(after.contains { $0.contains("Done. It was due May 22, 2099") }, "\(after)")
  }

  func test_parent_canFollowAlong_withNothingToPress() async {
    let window = host(screen(family: ParentViewingAthleteFixture.makeFamilyManager(authManager: mockAuth)))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains { $0.contains(self.firstStep) } }
    XCTAssertTrue(labels.contains { $0.contains(firstStep) && $0.contains("Due May 22, 2099") }, "\(labels)")
    XCTAssertTrue(labels.contains("Your athlete checks these off, and you can follow along here."), "\(labels)")
    XCTAssertFalse(labels.contains { $0.hasPrefix("Mark done") || $0.hasPrefix("Skip") }, "\(labels)")
  }

  func test_stepLink_goesToTheCoaches_andLeavesTheStepOpen() async throws {
    let window = host(screen(family: .athleteFixture(auth: mockAuth)))
    defer { window.isHidden = true }
    window.frame.size.height = 3000
    let link = "Go to the coaches you met"
    let everything = await reachable(in: window) { $0.contains(link) }
    for label in [link, "Choose schools and write to coaches", "Message your coaches"] {
      XCTAssertTrue(everything.contains(label), "\(label) missing from \(everything)")
    }
    let button = try XCTUnwrap(VoiceOverProbe.focusableElements(in: window).first { $0.accessibilityLabel == link })
    window.frame.size.height = 600
    let coaches = "Add the coaches you meet, then log what you talked about."
    XCTAssertFalse(traverse(window).contains(coaches))
    XCTAssertTrue(button.accessibilityActivate())
    let after = await reachable(in: window) { $0.contains(coaches) }
    XCTAssertTrue(after.contains(coaches), "\(after)")
    XCTAssertTrue(steps.writes.isEmpty)
  }

  func test_failedLoad_offersARetry_andShowsNoOpenSteps() async {
    steps.fetchError = URLError(.notConnectedToInternet)
    let window = host(screen(family: .athleteFixture(auth: mockAuth)))
    defer { window.isHidden = true }
    let message = "Couldn't load the steps. Check your connection and try again."
    let labels = await reachable(in: window) { $0.contains(message) }
    XCTAssertTrue(labels.contains(message), "\(labels)")
    XCTAssertTrue(labels.contains("Try again"), "\(labels)")
    XCTAssertFalse(labels.contains { $0.contains(firstStep) }, "\(labels)")
  }

  func test_aGame_hasNoSteps() async {
    let window = host(screen(family: .athleteFixture(auth: mockAuth), type: "game"))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains { $0.contains("Demo Camp") } }
    XCTAssertTrue(labels.contains { $0.contains("Demo Camp") }, "\(labels)")
    XCTAssertFalse(labels.contains { $0.contains("Before and after this event") }, "\(labels)")
    XCTAssertTrue(steps.familyIds.isEmpty)
  }
}
