import SwiftUI
import XCTest
@testable import TheRecruitingCompass

private struct NoNcaaMatch: NcaaDatabaseManaging {
  func lookup(schoolName: String, collegeId: String?) async -> NcaaLookupResult? { nil }
}

/// The school list and its sheets, read the way VoiceOver would.
final class EventSchoolsScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let service = MockEventSchoolsService()

  private func list() -> EventSchoolsViewModel {
    EventSchoolsViewModel(
      event: .demo(startDate: "2099-06-12", type: "camp", familyUnitId: "f1"), service: service,
      schoolsService: MockSchoolsService(), ncaaDatabase: NoNcaaMatch(), userId: "u1")
  }

  private func screen(_ list: EventSchoolsViewModel) -> some View {
    NavigationStack { EventSchoolsView(viewModel: list, colleges: MockCollegeScorecardService()) }
  }

  func test_noSchools_saysHowToFindThem() async {
    let window = host(screen(list()))
    defer { window.isHidden = true }
    let title = "The colleges at this event will show up here"
    let labels = await reachable(in: window) { $0.contains(title) }
    XCTAssertTrue(labels.contains(title), "\(labels)")
    XCTAssertTrue(labels.contains("Add schools"), "\(labels)")
  }

  func test_row_readsItsStatus_andEachButtonNamesTheSchool() async {
    service.rows = [.fixture(name: "Demo State", attendance: .expected, source: "Flyer", priority: .maybe)]
    let window = host(screen(list()))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains("Remove Demo State") }
    XCTAssertTrue(labels.contains { $0.contains("Demo State") && $0.contains("Expected, not confirmed \u{00B7} Flyer") }, "\(labels)")
    for label in ["Contact: Demo State", "Maybe: Demo State", "Skip: Demo State", "Update attendance for Demo State", "Remove Demo State"] {
      XCTAssertTrue(labels.contains(label), "\(label) missing from \(labels)")
    }
  }

  func test_priorityButtons_allStayReachable_atTheLargestTextSize() async {
    service.rows = [.fixture(name: "Demo State")]
    let window = host(screen(list()).environment(\.dynamicTypeSize, .accessibility5))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains("Skip: Demo State") }
    for label in ["Contact: Demo State", "Maybe: Demo State", "Skip: Demo State"] {
      XCTAssertTrue(labels.contains(label), "\(label) missing from \(labels)")
    }
  }

  func test_failedLoad_offersARetry() async {
    service.fetchError = URLError(.notConnectedToInternet)
    let window = host(screen(list()))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains("Try again") }
    XCTAssertTrue(labels.contains("Try again"), "\(labels)")
  }

  func test_failedChange_showsAnAlert() async {
    service.rows = [.fixture(name: "Demo State")]
    let list = list()
    let window = host(screen(list))
    defer { window.isHidden = true }
    _ = await reachable(in: window) { $0.contains("Remove Demo State") }
    service.writeError = URLError(.notConnectedToInternet)
    let isSaved = await list.setPriority(.skip, for: list.rows[0], gate: WriteGate())
    XCTAssertFalse(isSaved)
    var alert: UIAlertController?
    for _ in 0..<50 where alert == nil {
      alert = window.rootViewController?.presentedViewController as? UIAlertController
      try? await Task.sleep(for: .milliseconds(50))
    }
    XCTAssertEqual(alert?.message, "Couldn't update Demo State. Check your connection and try again.")
  }

  func test_eventPage_opensTheListForATournament_notAGame() async {
    for (type, isOffered) in [("tournament", true), ("game", false)] {
      let events = MockEventsService()
      events.stubbedFetchedEvent = .demo(name: "Demo Event", startDate: "2099-06-12", type: type, familyUnitId: "f1")
      let window = host(NavigationStack {
        EventDetailView(
          eventId: "e1", eventsService: events, stepsService: MockEventStepsService(), worthItService: MockWorthItService(),
          familyManager: family, authManager: mockAuth)
      })
      defer { window.isHidden = true }
      let labels = await reachable(in: window) { $0.contains("Choose your schools") || ($0.contains("Add metric") && !isOffered) }
      XCTAssertEqual(labels.contains { $0.contains("Choose your schools") }, isOffered, "\(type): \(labels)")
    }
  }
}
