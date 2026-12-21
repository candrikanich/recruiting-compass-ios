import XCTest
@testable import TheRecruitingCompass

/// The action items' part of the Next up list: whose they are, how their load went, and releasing queued ones.
@MainActor
final class DashboardViewModelNextUpTests: XCTestCase {
  nonisolated deinit {}

  private let auth = MockAuthManager()
  private let service = MockDashboardService()
  private lazy var family = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth)
  private lazy var sut = DashboardViewModel(authManager: auth, dashboardService: service, familyManager: family)

  func test_load_goesFromLoadingToLoadedToFailed() async {
    XCTAssertEqual(sut.suggestionsLoad, .loading)
    await sut.fetchSuggestions()
    XCTAssertEqual(sut.suggestionsLoad, .loaded)
    service.shouldThrowFetchSuggestions = true
    await sut.fetchSuggestions()
    XCTAssertEqual(sut.suggestionsLoad, .failed)
  }

  func test_actionItemsTurnedOff_haveNothingToWaitFor() {
    sut.widgetVisibility.widgets.actionItems = false
    XCTAssertEqual(sut.suggestionsLoad, .loaded)
  }

  func test_release_asksForTheSelectedAthleteThenReloads() async {
    service.stubbedSuggestions = [.next("a")]
    await sut.releaseQueuedSuggestions()
    XCTAssertEqual(service.releaseQueuedCallCount, 1)
    XCTAssertEqual(service.lastReleaseAthleteId, family.selectedAthlete?.userId)
    XCTAssertNotNil(service.lastReleaseAthleteId, "a parent's own id would release nothing")
    XCTAssertEqual(sut.suggestions.map(\.id), ["a"])
    XCTAssertFalse(sut.releaseSuggestionsFailed)
  }

  func test_failedRelease_saysSo_keepsTheList_andCanBeTriedAgain() async {
    service.stubbedSuggestions = [.next("a")]
    await sut.fetchSuggestions()
    service.shouldThrowReleaseQueued = true
    await sut.releaseQueuedSuggestions()
    XCTAssertTrue(sut.releaseSuggestionsFailed)
    XCTAssertFalse(sut.isReleasingSuggestions)
    XCTAssertEqual(sut.suggestions.map(\.id), ["a"])
    service.shouldThrowReleaseQueued = false
    await sut.releaseQueuedSuggestions()
    XCTAssertFalse(sut.releaseSuggestionsFailed)
  }

  func test_anotherAthletesItems_neverShowUnderTheNewOne() async {
    service.stubbedSuggestions = [.next("a")]
    await sut.fetchSuggestions()
    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    XCTAssertEqual(sut.suggestionsLoad, .loading, "the list waits instead of showing the last athlete's items")
    service.shouldThrowFetchSuggestions = true
    await sut.fetchSuggestions()
    XCTAssertTrue(sut.suggestions.isEmpty)
    XCTAssertEqual(sut.suggestionsLoad, .failed)
  }
}
