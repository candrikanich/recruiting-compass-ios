import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Screenshots of three real screens for review: loading in light and dark, and loaded, to compare the shape.
/// Demo data only (public repo). Kept as result-bundle attachments: `xcrun xcresulttool export attachments`.
final class SkeletonScreensScreenshotTests: SkeletonScreenTestCase {
  private func capture(_ screen: some View, name: String, dark: Bool = false, showing marker: String) async {
    let window = host(screen, dark: dark)
    defer { window.isHidden = true }
    let labels = await reachable(in: window) { labels in labels.contains { $0.contains(marker) } }
    XCTAssertTrue(labels.contains { $0.contains(marker) }, "\(name): \(marker) never appeared; got \(labels)")
    try? await Task.sleep(for: .milliseconds(300))
    _ = traverse(window)
    let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let attachment = XCTAttachment(image: image)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }

  func test_coaches_loadingAndLoaded() async {
    for dark in [false, true] {
      let gate = makeGate()
      await capture(coaches(MockCoachesService(), MissingCache(gate: gate)).0,
                    name: "coaches-loading-\(dark ? "dark" : "light")", dark: dark, showing: "Loading coaches")
      gate.open()
    }
    let service = MockCoachesService()
    service.stubbedSchools = [.mock(id: "test-school", name: "Demo State")]
    service.stubbedCoaches = [
      .mock(id: "c1", firstName: "Jordan", lastName: "Demo"),
      .mock(id: "c2", firstName: "Casey", lastName: "Sample", role: .assistant)
    ]
    await capture(coaches(service, MissingCache()).0, name: "coaches-loaded-light", showing: "Jordan")
  }

  func test_coachDetail_loadingAndLoaded() async {
    func screen(_ service: MockCoachesService, _ cache: MissingCache) -> some View {
      let viewModel = CoachDetailViewModel(coachId: "c1", coachesService: service,
                                           interactionsService: MockInteractionsService(), authManager: mockAuth,
                                           cache: cache)
      return NavigationStack {
        CoachDetailView(coachId: "c1", viewModel: viewModel, makeRealtimeService: { MockCoachDetailRealtimeService() })
      }
    }
    for dark in [false, true] {
      let gate = makeGate()
      await capture(screen(MockCoachesService(), MissingCache(gate: gate)),
                    name: "coach-detail-loading-\(dark ? "dark" : "light")", dark: dark,
                    showing: "Loading coach details")
      gate.open()
    }
    let service = MockCoachesService()
    service.stubbedCoaches = [.mock(id: "c1", firstName: "Jordan", lastName: "Demo")]
    await capture(screen(service, MissingCache()), name: "coach-detail-loaded-light", showing: "Jordan")
  }

  func test_tasks_loadingAndLoaded() async {
    for dark in [false, true] {
      let gate = makeGate()
      await capture(NavigationStack { tasks(MockTasksService(), MissingCache(gate: gate)).0 },
                    name: "tasks-loading-\(dark ? "dark" : "light")", dark: dark, showing: "Loading tasks")
      gate.open()
    }
    let service = MockTasksService()
    service.stubbedTasks = ["Demo transcript request", "Demo highlight video", "Demo campus visit"].enumerated()
      .map { index, title in
        TaskWithStatus(id: "t\(index)", title: title, gradeLevel: 10, category: "academic", required: true,
                       deadlineDate: nil, athleteTask: nil, hasIncompletePrerequisites: false)
      }
    await capture(NavigationStack { tasks(service, MissingCache()).0 }, name: "tasks-loaded-light",
                  showing: "Demo transcript request")
  }

  func test_events_loadingAndLoaded() async {
    for dark in [false, true] {
      let gate = makeGate()
      await capture(NavigationStack { events(MockEventsService(), MissingCache(gate: gate)).0 },
                    name: "events-loading-\(dark ? "dark" : "light")", dark: dark, showing: "Loading events")
      gate.open()
    }
    let service = MockEventsService()
    service.stubbedEvents = [FullEvent(
      id: "e1", name: "Demo Showcase", type: "showcase", schoolId: nil, location: nil, address: nil,
      city: nil, state: nil, startDate: "2027-03-01", startTime: nil, endDate: nil, endTime: nil,
      checkinTime: nil, url: nil, description: nil, eventSource: nil, cost: nil,
      registered: false, attended: false, performanceNotes: nil, userId: Self.athleteId,
      createdAt: Self.now, coachesPresent: nil, updatedAt: Self.now
    )]
    await capture(NavigationStack { events(service, MissingCache()).0 }, name: "events-loaded-light",
                  showing: "1 total event")
  }
}
