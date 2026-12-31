import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The coaches and results on the event page, read the way VoiceOver would.
final class EventCoachesScreenTests: SkeletonScreenTestCase {
  nonisolated deinit {}

  private let events = MockEventsService()

  private func page(type: String = "tournament", present: [String]? = nil) -> some View {
    events.stubbedFetchedEvent = .mock(type: type, coachesPresent: present)
    return NavigationStack {
      EventDetailView(
        eventId: "e1", eventsService: events, stepsService: MockEventStepsService(), worthItService: MockWorthItService(),
        familyManager: family, authManager: mockAuth)
    }
  }

  private func card(isMet: Bool) -> some View {
    let coach = Coach(id: "c1", firstName: "Demo", lastName: "Coach", position: "head", schoolId: "s1", createdAt: "", updatedAt: "")
    return List { EventCoachCard(coach: coach, schoolName: "Demo State", isMet: isMet) }
  }

  func test_coach_namesTheirSchool_andEachButtonNamesTheCoach() async {
    let window = host(card(isMet: true))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains("Remove Demo Coach") }
    for label in ["Meeting logged with Demo Coach", "Log another meeting with Demo Coach", "Remove Demo Coach"] {
      XCTAssertTrue(labels.contains(label), "\(label) missing from \(labels)")
    }
    XCTAssertTrue(labels.contains { $0.contains("Demo State") }, "\(labels)")
  }

  func test_coachButtons_stayReachable_atTheLargestTextSize() async {
    let window = host(card(isMet: false).environment(\.dynamicTypeSize, .accessibility5))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains("Remove Demo Coach") }
    for label in ["Log meeting with Demo Coach", "Remove Demo Coach"] {
      XCTAssertTrue(labels.contains(label), "\(label) missing from \(labels)")
    }
  }

  func test_onlyCoachesWhoWereMet_offerAFollowUp() async {
    events.stubbedSchools = [SchoolSummary(id: "s1", name: "Demo State", location: nil)]
    events.stubbedCoaches = [
      Coach(id: "a", firstName: "Demo", lastName: "Coach", email: "coach@example.com", schoolId: "s1", createdAt: "", updatedAt: ""),
      Coach(id: "b", firstName: "Sample", lastName: "Assistant", schoolId: "s1", createdAt: "", updatedAt: ""),
      Coach(id: "c", firstName: "Never", lastName: "Met", email: "met@example.com", schoolId: "s1", createdAt: "", updatedAt: "")
    ]
    events.stubbedContacts = [
      EventContact(coachId: "a", type: .inPersonVisit), EventContact(coachId: "b", type: .inPersonVisit),
      EventContact(coachId: "a", type: .email, direction: "outbound", occurredAt: "2026-04-17T16:00:00Z")
    ]
    let window = host(page(present: ["a", "b", "c"]))
    defer { window.isHidden = true }
    window.frame.size.height = 3000
    let labels = await reachable(in: window) { $0.contains("Write again to Demo Coach") }
    for label in ["Follow-up sent to Demo Coach April 17", "Write again to Demo Coach", "Check current NCAA rules",
                  "Add an email for Sample Assistant to write from here"] {
      XCTAssertTrue(labels.contains { $0.contains(label) }, "\(label) missing from \(labels)")
    }
    XCTAssertFalse(labels.contains { $0.contains("Follow up with Never Met") }, "\(labels)")
  }

  func test_noSchools_leadsToWhereOneCanBeAdded() async {
    for (type, link) in [("tournament", "Add schools"), ("game", "Choose a school")] {
      let window = host(page(type: type))
      defer { window.isHidden = true }
      let labels = await reachable(in: window) { $0.contains(link) }
      XCTAssertTrue(labels.contains(link), "\(type): \(labels)")
    }
  }

  func test_editForm_hasASchoolToChoose_orSaysWhereToAddOne() async {
    func form(_ names: [String: String]?, saved: String? = nil) -> EditEventSheet {
      EditEventSheet(
        editData: .constant(EditEventData(schoolId: saved)), schoolNames: names, savedSchoolId: saved, isSaving: false,
        onSave: {}, onCancel: {})
    }
    for (view, text) in [
      (form(["s1": "Demo State"]), "No school"), (form(["s1": "Demo State"], saved: "s1"), "Demo State"),
      (form([:]), "You haven't saved any schools yet"), (form([:], saved: "gone"), "Current school")
    ] {
      let window = host(view)
      defer { window.isHidden = true }
      let labels = await reachable(in: window) { $0.contains { $0.contains(text) } }
      XCTAssertTrue(labels.contains { $0.contains(text) }, "\(text) missing from \(labels)")
    }
  }

  func test_failedCoaches_offerARetry() async {
    events.shouldThrowFetchCoaches = true
    let window = host(page(type: "game"))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains("Try again") }
    XCTAssertTrue(labels.contains("Try again"), "\(labels)")
  }

  func test_resultWithoutASource_saysSo() async {
    let metric = PerformanceMetric(
      id: "m1", userId: "u", metricType: MetricType(rawValue: "event_time"), value: 112.4, unit: "", recordedDate: .now, eventId: "e1",
      verified: false, notes: nil, createdAt: .now, updatedAt: .now)
    let window = host(MetricCardView(metric: metric))
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { $0.contains { $0.contains("No source added") } }
    XCTAssertTrue(labels.contains { $0.contains("1:52.40, No source added, ") }, "\(labels)")
  }
}
