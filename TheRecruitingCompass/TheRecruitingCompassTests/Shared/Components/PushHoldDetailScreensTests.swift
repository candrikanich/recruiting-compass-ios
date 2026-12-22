import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// Event and offer details open with a zoom from their list row. Their loaded content must wait for the push to
/// settle (PushSettle), like the school, coach and interaction details, so the nav bar is right from the first
/// frame. Each test rests on the real screen with the data already loaded and checks it is still held.
final class PushHoldDetailScreensTests: SkeletonScreenTestCase {
  private func signedInAuth() -> MockAuthManager {
    let auth = MockAuthManager()
    auth.setMockUser(User(
      id: "test-user-id", email: "test@example.com", emailConfirmedAt: "2026-01-01T00:00:00Z",
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: nil
    ))
    return auth
  }

  func test_eventDetail_loadedContentWaitsForThePushToSettle() async {
    let service = MockEventsService()
    service.stubbedFetchedEvent = .mock(name: "Spring Showcase 2026")
    let screen = NavigationStack { EventDetailView(eventId: "event-1", eventsService: service, authManager: signedInAuth()) }
    let window = host(screen)
    defer { window.isHidden = true }

    while service.fetchEventCallCount == 0 { try? await Task.sleep(for: .milliseconds(10)) }
    try? await Task.sleep(for: .milliseconds(100))

    let held = traverse(window)
    XCTAssertTrue(held.contains("Loading event details"), "the loaded event shows before the push settles: \(held)")
    XCTAssertFalse(held.contains { $0.contains("Spring Showcase 2026") }, "event content leaked mid-push: \(held)")

    let settled = await reachable(in: window) { !$0.contains("Loading event details") }
    XCTAssertFalse(settled.contains("Loading event details"), "skeleton stays after the push settles: \(settled)")
    XCTAssertTrue(settled.contains { $0.contains("Spring Showcase 2026") }, "event content never shows: \(settled)")
  }

  /// The actions menu depends on the loaded event, so adding it while the push still plays rebuilds the nav bar
  /// mid-zoom. The UI E2E cannot see this: its check runs before the event has loaded.
  func test_eventDetail_actionsMenuWaitsForThePushToSettle() async {
    let service = MockEventsService()
    service.stubbedFetchedEvent = .mock(name: "Spring Showcase 2026")
    let screen = NavigationStack { EventDetailView(eventId: "event-1", eventsService: service, authManager: signedInAuth()) }
    let window = host(screen)
    defer { window.isHidden = true }

    while service.fetchEventCallCount == 0 { try? await Task.sleep(for: .milliseconds(10)) }
    try? await Task.sleep(for: .milliseconds(100))

    let held = traverse(window)
    XCTAssertTrue(held.contains("Loading event details"), "the event had not loaded into a held push: \(held)")
    XCTAssertFalse(held.contains("Event actions"), "the actions menu shows before the push settles: \(held)")

    let settled = await reachable(in: window) { $0.contains("Event actions") }
    XCTAssertTrue(settled.contains("Event actions"), "the actions menu never shows once the push settled: \(settled)")
  }

  /// Settling alone must not add the menu: with no event loaded, "Edit event" and "Delete event" would act on
  /// nothing over the error view.
  func test_eventDetail_actionsMenuStaysHiddenWhenTheEventFailsToLoad() async {
    let service = MockEventsService()
    service.shouldThrowFetchEvent = true
    service.fetchEventErrorCode = 500
    let screen = NavigationStack { EventDetailView(eventId: "event-1", eventsService: service, authManager: signedInAuth()) }
    let window = host(screen)
    defer { window.isHidden = true }

    let failed = await reachable(in: window) { $0.contains("Retry") }
    XCTAssertTrue(failed.contains("Failed to load event. Please try again."), "the error view never shows: \(failed)")
    XCTAssertTrue(failed.contains("Retry"), "the error view has no retry: \(failed)")

    // Polls ~3 s, well past PushSettle.duration, so the push has settled before the menu is ruled out.
    let settled = await reachable(in: window) { $0.contains("Event actions") }
    XCTAssertTrue(settled.contains("Retry"), "the error view went away once the push settled: \(settled)")
    XCTAssertFalse(settled.contains("Event actions"), "the actions menu shows with no event loaded: \(settled)")
  }

  func test_offerDetail_loadedContentWaitsForThePushToSettle() async {
    let service = MockOffersService()
    let viewModel = OfferDetailViewModel(
      offerId: "offer-1", offersService: service, authManager: signedInAuth(), cache: InMemoryCache()
    )
    let window = host(NavigationStack { OfferDetailView(offerId: "offer-1", viewModel: viewModel) })
    defer { window.isHidden = true }

    while viewModel.offer == nil { try? await Task.sleep(for: .milliseconds(10)) }
    try? await Task.sleep(for: .milliseconds(50))

    let held = traverse(window)
    XCTAssertTrue(held.contains("Loading offer details"), "the loaded offer shows before the push settles: \(held)")
    XCTAssertFalse(held.contains { $0.contains("Status:") }, "offer content leaked mid-push: \(held)")

    let settled = await reachable(in: window) { !$0.contains("Loading offer details") }
    XCTAssertFalse(settled.contains("Loading offer details"), "skeleton stays after the push settles: \(settled)")
    XCTAssertTrue(settled.contains { $0.contains("Status:") }, "offer content never shows: \(settled)")
  }
}
