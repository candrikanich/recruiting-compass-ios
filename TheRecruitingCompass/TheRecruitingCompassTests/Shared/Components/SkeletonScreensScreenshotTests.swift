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

  func test_calendar_loadingAndLoaded() async {
    for dark in [false, true] {
      let gate = makeGate()
      await capture(NavigationStack { calendar(cache: MissingCache(gate: gate)).0 },
                    name: "calendar-loading-\(dark ? "dark" : "light")", dark: dark, showing: "Loading calendar")
      gate.open()
    }
    let service = MockEventsService()
    service.stubbedEvents = [.demo(startDate: "2027-03-01")]
    await capture(NavigationStack { calendar(events: service).0 }, name: "calendar-loaded-light", showing: "Demo Showcase")
  }
}
