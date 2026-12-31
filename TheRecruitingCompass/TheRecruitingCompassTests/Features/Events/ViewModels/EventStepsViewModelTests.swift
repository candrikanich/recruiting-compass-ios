import Supabase
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class EventStepsViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let service = MockEventStepsService()
  private let gate = WriteGate()
  private let event = FullEvent.demo(startDate: "2027-06-12", createdAt: "2027-05-01T12:00:00Z", familyUnitId: "f1")
  private let offline = URLError(.notConnectedToInternet)

  private func makeSUT(family: FamilyManager? = nil, today: String = "2027-05-02") -> EventStepsViewModel {
    EventStepsViewModel(
      service: service, familyManager: family ?? .athleteFixture(), writeGate: gate, today: { today })
  }

  private func statuses(_ sut: EventStepsViewModel) -> [EventStepStatus?] { sut.steps(for: event).map(\.status) }

  func test_markDone_savesTheDateItWasDue_inTheEventsFamily_andUndoReopensIt() async {
    let sut = makeSUT()
    await sut.load(event)
    XCTAssertEqual(sut.state, .ready)
    let first = sut.steps(for: event)[0]

    let isDone = await sut.record(first, as: .completed, for: event)
    XCTAssertTrue(isDone)
    XCTAssertEqual(statuses(sut), [.completed, nil, nil, nil])

    let isUndone = await sut.undo(sut.steps(for: event)[0], for: event)
    XCTAssertTrue(isUndone)
    XCTAssertEqual(statuses(sut), [nil, nil, nil, nil])
    XCTAssertEqual(service.writes, ["add plan_schools_and_invites completed 2027-05-22 f1", "remove plan_schools_and_invites f1"])
    XCTAssertEqual(Set(service.familyIds), ["f1"])
  }

  func test_skip_isSavedAsSkipped() async {
    let sut = makeSUT()
    await sut.load(event)
    _ = await sut.record(sut.steps(for: event)[1], as: .skipped, for: event)
    XCTAssertEqual(statuses(sut), [nil, .skipped, nil, nil])
  }

  func test_failedSave_leavesTheStepOpen_saysWhichOne_andARetryClearsIt() async {
    let sut = makeSUT()
    await sut.load(event)
    let step = sut.steps(for: event)[0]
    service.writeError = offline
    let isSaved = await sut.record(step, as: .completed, for: event)
    XCTAssertFalse(isSaved)
    XCTAssertEqual(sut.failedKey, step.key)
    XCTAssertEqual(statuses(sut), [nil, nil, nil, nil])
    XCTAssertFalse(sut.isSaving)

    service.writeError = nil
    let isRetried = await sut.record(step, as: .completed, for: event)
    XCTAssertTrue(isRetried)
    XCTAssertNil(sut.failedKey)
  }

  func test_failedSave_andFailedReadBack_keepsWhatWasShown() async {
    let sut = makeSUT()
    await sut.load(event)
    service.writeError = offline
    service.readBackError = offline
    let isSaved = await sut.record(sut.steps(for: event)[0], as: .completed, for: event)
    XCTAssertFalse(isSaved)
    XCTAssertEqual(sut.state, .ready)
    XCTAssertEqual(statuses(sut), [nil, nil, nil, nil])
  }

  func test_saveThatLandedAlthoughItsReplyWasLost_isNotAFailure() async {
    let sut = makeSUT()
    await sut.load(event)
    service.writeError = offline
    service.writeLandsAnyway = true
    let isSaved = await sut.record(sut.steps(for: event)[0], as: .completed, for: event)
    XCTAssertTrue(isSaved)
    XCTAssertNil(sut.failedKey)
    XCTAssertEqual(statuses(sut)[0], .completed)
  }

  func test_savedElsewhereAsSomethingElse_showsWhatIsReallySaved() async {
    let sut = makeSUT()
    await sut.load(event)
    let step = sut.steps(for: event)[0]
    service.saved[event.id] = [EventStepRecord(stepKey: step.key, status: .skipped, dueOn: step.dueOn)]
    service.writeError = PostgrestError(code: "23505", message: "duplicate key")
    let isSaved = await sut.record(step, as: .completed, for: event)
    XCTAssertFalse(isSaved)
    XCTAssertEqual(sut.failedKey, step.key)
    XCTAssertEqual(statuses(sut)[0], .skipped)
  }

  func test_savedButCantBeReadBack_showsTheSave() async {
    let sut = makeSUT()
    await sut.load(event)
    service.readBackError = offline
    let isSaved = await sut.record(sut.steps(for: event)[0], as: .completed, for: event)
    XCTAssertTrue(isSaved)
    XCTAssertEqual(statuses(sut)[0], .completed)
    let isUndone = await sut.undo(sut.steps(for: event)[0], for: event)
    XCTAssertTrue(isUndone)
    XCTAssertNil(statuses(sut)[0])
  }

  func test_parent_seesProgress_andCantChangeIt() async {
    let sut = makeSUT(family: ParentViewingAthleteFixture.makeFamilyManager(authManager: MockAuthManager()))
    service.saved[event.id] = [EventStepRecord(stepKey: "get_ready", status: .completed, dueOn: "2027-06-11")]
    await sut.load(event)
    XCTAssertTrue(sut.isParent)
    XCTAssertFalse(sut.canChange)
    XCTAssertEqual(statuses(sut), [nil, nil, .completed, nil])
    let isSaved = await sut.record(sut.steps(for: event)[0], as: .completed, for: event)
    XCTAssertFalse(isSaved)
    XCTAssertTrue(service.writes.isEmpty)
  }

  func test_readOnlyPlan_savesNothing_andSaysWhy() async {
    let sut = makeSUT()
    await sut.load(event)
    gate.isReadOnly = { true }
    let isSaved = await sut.record(sut.steps(for: event)[0], as: .completed, for: event)
    XCTAssertFalse(isSaved)
    XCTAssertTrue(service.writes.isEmpty)
    XCTAssertTrue(gate.isShowingNotice)
    XCTAssertNil(sut.failedKey)
    XCTAssertFalse(sut.isSaving)
  }

  func test_planThatEndedWhileOpen_explainsThePlan_notTheConnection() async {
    let sut = makeSUT()
    await sut.load(event)
    gate.cannotWrite = { true }
    service.writeError = PostgrestError(code: "42501", message: "row-level security")
    _ = await sut.record(sut.steps(for: event)[0], as: .completed, for: event)
    XCTAssertTrue(gate.isShowingNotice)
    XCTAssertNil(sut.failedKey)
  }

  func test_failedLoad_isNotAListOfOpenSteps_andRetryRecovers() async {
    let sut = makeSUT()
    service.fetchError = offline
    await sut.load(event)
    XCTAssertEqual(sut.state, .failed)
    service.fetchError = nil
    await sut.load(event)
    XCTAssertEqual(sut.state, .ready)
  }

  func test_eventWithoutAFamily_failsToLoad_withoutAsking() async {
    let sut = makeSUT()
    await sut.load(.demo(startDate: "2027-06-12"))
    XCTAssertEqual(sut.state, .failed)
    XCTAssertTrue(service.familyIds.isEmpty)
  }

  /// A refresh that started before a save must not bring the finished step back as open.
  func test_refreshAnsweringAfterASave_isIgnored() async {
    let sut = makeSUT()
    await sut.load(event)
    let hold = AsyncGate(blockedEntries: 1)
    service.fetchGate = hold
    let refresh = Task { await sut.load(event) }
    let isWaiting = await hold.untilEntered()
    XCTAssertTrue(isWaiting)

    let isSaved = await sut.record(sut.steps(for: event)[0], as: .completed, for: event)
    XCTAssertTrue(isSaved)
    hold.open()
    await refresh.value
    XCTAssertEqual(statuses(sut)[0], .completed)
  }

  func test_secondTapWhileSaving_sendsNothing() async {
    let sut = makeSUT()
    await sut.load(event)
    let hold = AsyncGate(blockedEntries: 1)
    service.fetchGate = hold
    let step = sut.steps(for: event)[0]
    let first = Task { await sut.record(step, as: .completed, for: event) }
    let isWaiting = await hold.untilEntered()
    XCTAssertTrue(isWaiting)
    let second = await sut.record(step, as: .skipped, for: event)
    XCTAssertFalse(second)
    hold.open()
    _ = await first.value
    XCTAssertEqual(service.writes.count, 1)
  }
}
