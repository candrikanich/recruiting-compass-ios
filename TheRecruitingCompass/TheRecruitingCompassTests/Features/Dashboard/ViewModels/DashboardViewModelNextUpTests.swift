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

  /// A family reload can move the selection by itself (the athlete just joined), with a load for the old one running.
  func test_athleteChangedMidLoad_loadsTheNewAthleteInsteadOfJoiningTheOldLoad() async {
    let gate = AsyncGate()
    service.fetchGate = gate
    let first = Task { await sut.loadIfStale() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "the first athlete's items are being requested")

    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    let second = Task { await sut.loadIfStale() }
    await Task.yield()
    gate.open()
    await first.value
    await second.value

    XCTAssertEqual(sut.suggestionsLoad, .loaded)
    XCTAssertEqual(service.lastSuggestionsAthleteId, ParentViewingAthleteFixture.secondAthleteUserId)
  }

  // MARK: - Action items switch

  /// "Try again" and a release reach the same fetch.
  func test_actionItemsTurnedOff_areNeverFetchedOrListed() async {
    service.stubbedSuggestions = [.next("off")]
    sut.widgetVisibility.widgets.actionItems = false

    await sut.fetchSuggestions()
    await sut.releaseQueuedSuggestions()

    XCTAssertEqual(service.fetchSuggestionsCallCount, 0)
    XCTAssertTrue(sut.suggestions.isEmpty)
  }

  // MARK: - Guards

  func test_anAnswerThatArrivesAfterTheAthleteChanged_isDropped() async {
    let gate = AsyncGate()
    service.fetchGate = gate
    service.stubbedSuggestions = [.next("a")]
    let fetch = Task { await sut.fetchSuggestions() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    gate.open()
    await fetch.value

    XCTAssertTrue(sut.suggestions.isEmpty)
  }

  func test_aSecondTapWhileReleasing_doesNothing() async {
    let gate = AsyncGate(blockedEntries: 1)
    service.releaseGate = gate
    let first = Task { await sut.releaseQueuedSuggestions() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    await sut.releaseQueuedSuggestions()
    XCTAssertEqual(service.releaseQueuedCallCount, 1)
    gate.open()
    await first.value
  }
}
