import Foundation
import XCTest
@testable import TheRecruitingCompass

extension FullEvent {
  static func demo(
    id: String = "e1", name: String = "Demo Showcase", startDate: String, endDate: String? = nil, city: String? = nil
  ) -> FullEvent {
    FullEvent(
      id: id, name: name, type: "showcase", schoolId: nil, location: nil, address: nil, city: city, state: nil,
      startDate: startDate, startTime: nil, endDate: endDate, endTime: nil, checkinTime: nil, url: nil, description: nil,
      eventSource: nil, cost: nil, registered: false, attended: false, performanceNotes: nil, userId: "athlete",
      createdAt: "2026-11-01T00:00:00Z", coachesPresent: nil, updatedAt: "2026-11-01T00:00:00Z")
  }
}

/// The same rules as web `tests/unit/utils/calendarItems.spec.ts`.
@MainActor
final class CalendarItemTests: XCTestCase {
  nonisolated deinit {}

  private func deadlines(_ rows: (label: String, date: String)...) -> [UnifiedDeadline] {
    DeadlinesMerge.unify(
      userDeadlines: rows.enumerated().map { index, row in
        Deadline(id: "\(index)", userId: "u", familyUnitId: "f", label: row.label, deadlineDate: row.date,
                 category: .application, schoolId: nil, createdAt: nil, updatedAt: nil)
      }, milestones: [])
  }

  func testOneListSoonestFirst() {
    let items = [CalendarItem](
      events: [.demo(name: "Camp", startDate: "2027-01-10"), .demo(id: "e2", name: "Visit", startDate: "2027-01-01")],
      deadlines: deadlines(("FAFSA", "2027-01-05")))
    XCTAssertEqual(items.map(\.title), ["Visit", "FAFSA", "Camp"])
  }

  func testFiltersByKindAndSearchesNamesAndPlaces() {
    let items = [CalendarItem](
      events: [.demo(name: "Camp", startDate: "2027-01-10", city: "Athens")],
      deadlines: deadlines(("Athens application", "2027-01-05"), ("FAFSA", "2027-01-05")))
    XCTAssertEqual(items.filtered(by: .events, search: "").map(\.title), ["Camp"])
    XCTAssertEqual(items.filtered(by: .deadlines, search: "").map(\.title), ["Athens application", "FAFSA"])
    XCTAssertEqual(items.filtered(by: .all, search: " athens ").map(\.title), ["Athens application", "Camp"])
  }

  func testMultiDayEventIsUpcomingUntilItsLastDayIsOver() {
    let items = [CalendarItem](events: [.demo(startDate: "2027-01-10", endDate: "2027-01-12")], deadlines: [])
    XCTAssertEqual(items.upcoming(from: "2027-01-12").count, 1)
    XCTAssertEqual(items.past(before: "2027-01-13").count, 1)
    XCTAssertEqual(["2027-01-09", "2027-01-10", "2027-01-12", "2027-01-13"].map { items.on(day: $0).count }, [0, 1, 1, 0])
  }

  func testEndBeforeStartIsIgnored() {
    let items = [CalendarItem](events: [.demo(startDate: "2027-01-10", endDate: "2027-01-01")], deadlines: [])
    XCTAssertEqual(items.upcoming(from: "2027-01-10").count, 1)
  }

  func testPastIsNewestFirstAndMonthsKeepListOrder() {
    let items = [CalendarItem](
      events: [.demo(name: "Old", startDate: "2026-01-01")], deadlines: deadlines(("Recent", "2026-05-01")))
    let past = items.past(before: "2027-01-01")
    XCTAssertEqual(past.map(\.title), ["Recent", "Old"])
    XCTAssertEqual(past.groupedByMonth.map(\.month), ["2026-05", "2026-01"])
  }
}

@MainActor
final class CalendarViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let events = MockEventsService()
  private let deadlines = MockDeadlinesService()
  private let auth = MockAuthManager()

  private lazy var family = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth)

  private func makeSUT(cache: (any CacheManaging)? = nil) -> CalendarViewModel {
    let noProfile = MockPreferenceService()
    noProfile.errorToThrow = URLError(.notConnectedToInternet)
    return CalendarViewModel(
      events: EventsListViewModel(
        eventsService: events, familyManager: family, authManager: auth, cache: cache ?? InMemoryCache()),
      deadlines: DeadlinesListViewModel(
        service: deadlines, familyManager: family, authManager: auth, preferenceService: noProfile))
  }

  private func stubDeadline(_ label: String = "FAFSA") {
    deadlines.deadlines = [Deadline(
      id: "d1", userId: "u", familyUnitId: ParentViewingAthleteFixture.familyUnitId, label: label,
      deadlineDate: "2099-01-05", category: .financial_aid, schoolId: nil, createdAt: nil, updatedAt: nil)]
  }

  func testLoadsBothLists() async {
    events.stubbedEvents = [.demo(name: "Camp", startDate: "2099-01-10")]
    stubDeadline()
    let sut = makeSUT()
    XCTAssertTrue(sut.showsSkeleton)
    await sut.load()
    XCTAssertFalse(sut.showsSkeleton)
    XCTAssertEqual(sut.upcoming.flatMap(\.items).map(\.title), ["FAFSA", "Camp"])
  }

  func testOneListFailingStillShowsTheOther() async {
    events.shouldThrowFetchEvents = true
    stubDeadline()
    let sut = makeSUT()
    await sut.load()
    XCTAssertTrue(sut.events.loadFailed)
    XCTAssertFalse(sut.deadlines.loadFailed)
    XCTAssertEqual(sut.visibleItems.map(\.title), ["FAFSA"])
    XCTAssertNil(sut.actionError, "a failed load has its own row, not an alert")
  }

  func testFailedDeleteAlertsAndKeepsTheRow() async {
    events.stubbedEvents = [.demo(startDate: "2099-01-10")]
    let sut = makeSUT()
    await sut.load()
    events.shouldThrowDeleteEvent = true
    await sut.delete(sut.visibleItems[0])
    XCTAssertTrue(sut.isShowingActionError)
    XCTAssertFalse(sut.events.loadFailed)
    XCTAssertEqual(sut.visibleItems.count, 1)
    sut.isShowingActionError = false
    XCTAssertNil(sut.actionError)
  }

  func testSwitchingAthleteClearsTheFirstAthletesDatesEvenWhenLoadingFails() async {
    events.stubbedEvents = [.demo(startDate: "2099-01-10")]
    stubDeadline()
    let sut = makeSUT()
    await sut.load()
    XCTAssertEqual(sut.visibleItems.count, 2)

    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    events.shouldThrowFetchEvents = true
    deadlines.fetchError = URLError(.notConnectedToInternet)
    await sut.load()

    XCTAssertTrue(sut.visibleItems.isEmpty)
    XCTAssertTrue(sut.hasFailure)
  }

  func testALateAnswerForTheFirstAthleteIsIgnored() async {
    let gate = AsyncGate(blockedEntries: 1)
    deadlines.fetchGate = AsyncGate(blockedEntries: 1)
    let sut = makeSUT(cache: MissingCache(gate: gate))
    let firstLoad = Task { await sut.load() }
    let eventsWaiting = await gate.untilEntered()
    let deadlinesWaiting = await deadlines.fetchGate?.untilEntered()
    XCTAssertTrue(eventsWaiting)
    XCTAssertEqual(deadlinesWaiting, true)

    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    events.stubbedEvents = [.demo(name: "Second's camp", startDate: "2099-01-10")]
    stubDeadline("Second's FAFSA")
    await sut.load()

    events.stubbedEvents = [.demo(name: "First's camp", startDate: "2099-01-10")]
    stubDeadline("First's FAFSA")
    gate.open()
    deadlines.fetchGate?.open()
    await firstLoad.value

    XCTAssertEqual(sut.visibleItems.map(\.title), ["Second's FAFSA", "Second's camp"])
  }

  func testChangingMonthClearsTheSelectedDay() {
    let sut = makeSUT()
    let title = sut.displayedMonthTitle
    sut.selectedDay = "2099-01-10"
    sut.showMonth(offsetBy: 1)
    XCTAssertNil(sut.selectedDay)
    XCTAssertNotEqual(sut.displayedMonthTitle, title)
    XCTAssertEqual(sut.monthDays.count, 42)
  }
}
