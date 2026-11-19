import os
import XCTest
@testable import TheRecruitingCompass

actor Latch {
  private var continuation: CheckedContinuation<Void, Never>?
  private var released = false
  func wait() async {
    if released { return }
    await withCheckedContinuation { continuation = $0 }
  }
  func release() {
    released = true
    continuation?.resume()
    continuation = nil
  }
}

/// fetchPhase call N waits on latches[N]; later calls pass straight through.
final class OrderedGate: @unchecked Sendable {
  private let counter = OSAllocatedUnfairLock(initialState: 0)
  let latches: [Latch]
  init(_ count: Int) { latches = (0..<count).map { _ in Latch() } }
  func pass() async {
    let index = counter.withLock { value -> Int in
      defer { value += 1 }
      return value
    }
    if index < latches.count { await latches[index].wait() }
  }
}

@MainActor
final class TimelineViewModelStaleLoadTests: XCTestCase {
  nonisolated deinit {}

  private var api: MockTimelineAPIService!
  private var dashboard: MockDashboardService!
  private var family: FamilyManager!
  private var sut: TimelineViewModel!

  private func progress(_ percent: Double) -> MilestoneProgress {
    MilestoneProgress(phase: .freshman, required: [], completed: [], remaining: [], percentComplete: percent)
  }

  override func setUp() async throws {
    api = MockTimelineAPIService()
    dashboard = MockDashboardService()
    let auth = MockAuthManager()
    family = ParentViewingAthleteFixture.makeFamilyManager(authManager: auth)
    sut = TimelineViewModel(
      tasksService: MockTasksService(),
      apiService: api,
      preferenceService: MockPreferenceManager(),
      authManager: auth,
      familyManager: family,
      dashboardService: dashboard
    )
  }

  override func tearDown() {
    sut = nil
    family = nil
    dashboard = nil
    api = nil
  }

  private func step(_ id: String) -> WhatMattersItem {
    WhatMattersItem(taskId: id, title: id, whyItMatters: "why", category: "c", priority: 1, isRequired: true)
  }

  private func waitFor(_ condition: () -> Bool) async {
    for _ in 0..<10_000 where !condition() { await Task.yield() }
    XCTAssertTrue(condition(), "timed out waiting")
  }

  private func signals(_ coaches: Int, _ school: String) -> FirstRunSignals {
    FirstRunSignals(coachCount: coaches, conversationCount: coaches, favoriteSchoolName: school)
  }

  /// Athlete A's summary load starts first. Only the endpoint named by `hold` is gated, so each stale write guard
  /// is exercised on its own rather than being covered for by an earlier one.
  private enum Hold { case phase, status, items, signals }

  private func startAthleteA(holding hold: Hold, gate: OrderedGate, full: Bool = false) async -> Task<Void, Never> {
    let wait: @Sendable () async -> Void = { await gate.pass() }
    switch hold {
    case .phase: api.fetchPhaseGate = wait
    case .status: api.fetchStatusGate = wait
    case .items: api.fetchWhatMattersGate = wait
    case .signals: dashboard.fetchFirstRunSignalsGate = wait
    }
    api.stubbedPhase = .senior
    api.stubbedMilestoneProgress = progress(70)
    api.stubbedStatusScore = 80
    api.stubbedWhatMatters = [step("A1")]
    dashboard.stubbedFirstRunSignals = signals(5, "A")
    let load = Task { if full { await sut.load() } else { await sut.loadSummary() } }
    await waitFor {
      api.phaseCallCount == 1 && api.statusCallCount == 1 && api.whatMattersCallCount == 1
        && dashboard.requestedFirstRunSignalFamilyUnitIds.count == 1
    }
    return load
  }

  private func switchToAthleteB() {
    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    api.stubbedPhase = .freshman
    api.stubbedMilestoneProgress = progress(10)
    api.stubbedStatusScore = 40
    api.stubbedWhatMatters = [step("B1")]
    dashboard.stubbedFirstRunSignals = signals(1, "B")
  }

  private func assertShowsB(file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(sut.currentPhase, .freshman, file: file, line: line)
    XCTAssertEqual(sut.milestoneProgress?.percentComplete, 10.0, file: file, line: line)
    XCTAssertEqual(sut.statusScore?.score, 40, file: file, line: line)
    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["B1"], file: file, line: line)
    XCTAssertTrue(sut.isPhaseResolved, file: file, line: line)
    XCTAssertEqual(sut.favoriteSchoolName, "B", file: file, line: line)
    XCTAssertNil(sut.errorMessage, file: file, line: line)
  }

  // MARK: - Each success-path guard on its own

  func testStaleLoad_phaseLandsLate_doesNotOverwriteTheNewAthletesPhase() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .phase, gate: gate)
    switchToAthleteB()
    await sut.loadSummary()

    await gate.latches[0].release()
    await loadA.value

    assertShowsB()
  }

  func testStaleLoad_statusLandsLate_doesNotOverwriteTheNewAthletesScore() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .status, gate: gate)
    switchToAthleteB()
    await sut.loadSummary()

    await gate.latches[0].release()
    await loadA.value

    assertShowsB()
  }

  func testStaleLoad_itemsLandLate_doNotReplaceTheNewAthletesSteps() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .items, gate: gate)
    switchToAthleteB()
    await sut.loadSummary()

    await gate.latches[0].release()
    await loadA.value

    assertShowsB()
    XCTAssertEqual(sut.currentTask?.taskId, "B1")
  }

  func testStaleLoad_finalStep_doesNotMarkTheNewAthletesFailedLoadResolved() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .signals, gate: gate)
    await waitFor { self.sut.whatMattersItems.map(\.taskId) == ["A1"] }
    switchToAthleteB()
    api.shouldThrowError = true
    await sut.loadSummary()
    XCTAssertFalse(sut.isPhaseResolved)

    await gate.latches[0].release()
    await loadA.value

    XCTAssertFalse(sut.isPhaseResolved)
    XCTAssertTrue(sut.nextSteps.isEmpty)
  }

  func testStaleLoad_landingAfterASwitchWithNoReloadYet_showsNothingForTheNewAthlete() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .phase, gate: gate)
    switchToAthleteB()

    await gate.latches[0].release()
    await loadA.value

    XCTAssertNotEqual(sut.currentPhase, .senior)
    XCTAssertNil(sut.statusScore)
    XCTAssertTrue(sut.nextSteps.isEmpty)
    XCTAssertFalse(sut.isPhaseResolved)
  }

  // MARK: - First-run signals guards

  func testStaleLoad_signalsLandLate_doNotReplaceTheNewAthletesSignals() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .signals, gate: gate)
    switchToAthleteB()
    await sut.loadSummary()

    await gate.latches[0].release()
    await loadA.value

    assertShowsB()
    XCTAssertNotNil(sut.visibleStatus)
  }

  func testStaleLoad_signalsFailLate_doNotBlankTheNewAthletesSignals() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .signals, gate: gate)
    switchToAthleteB()
    await sut.loadSummary()
    dashboard.shouldThrowFetchFirstRunSignals = true

    await gate.latches[0].release()
    await loadA.value

    XCTAssertEqual(sut.favoriteSchoolName, "B")
    XCTAssertNotNil(sut.visibleStatus)
  }

  // MARK: - Failure paths

  func testStaleLoad_failsLate_doesNotBlankTheNewAthletesCard() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .phase, gate: gate)
    switchToAthleteB()
    await sut.loadSummary()
    api.shouldThrowError = true

    await gate.latches[0].release()
    await loadA.value

    assertShowsB()
    XCTAssertTrue(sut.shouldShowNextStepsCard)
  }

  func testStaleFullLoad_failsLate_doesNotShowAnErrorOverTheNewAthletesData() async {
    let gate = OrderedGate(1)
    let loadA = await startAthleteA(holding: .phase, gate: gate, full: true)
    switchToAthleteB()
    await sut.loadSummary()
    api.shouldThrowError = true

    await gate.latches[0].release()
    await loadA.value

    assertShowsB()
  }

  func testStaleLoad_finishingFirst_doesNotClearLoadingForTheNewerLoad() async {
    let gate = OrderedGate(2)
    let loadA = await startAthleteA(holding: .phase, gate: gate)
    switchToAthleteB()
    let loadB = Task { await sut.loadSummary() }
    await waitFor { self.api.phaseCallCount == 2 }

    await gate.latches[0].release()
    await loadA.value
    XCTAssertTrue(sut.isLoading, "the newer load is still running")

    await gate.latches[1].release()
    await loadB.value
    XCTAssertFalse(sut.isLoading)
    assertShowsB()
  }

  // MARK: - Same athlete

  func testOlderLoadForTheSameAthlete_landingAfterANewerSession_doesNotReplaceIt() async {
    let gate = OrderedGate(1)
    api.fetchPhaseGate = { await gate.pass() }
    api.stubbedWhatMatters = [step("A-old")]
    let loadOld = Task { await sut.loadSummary() }
    await waitFor { self.api.phaseCallCount == 1 && self.api.whatMattersCallCount == 1 }

    ParentViewingAthleteFixture.selectSecondAthlete(in: family)
    await sut.loadSummary()
    family.selectedAthleteId = "member-athlete-1"
    api.stubbedWhatMatters = [step("A-new")]
    await sut.loadSummary()
    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["A-new"])

    await gate.latches[0].release()
    await loadOld.value

    XCTAssertEqual(sut.nextSteps.map(\.taskId), ["A-new"])
  }

  func testRefreshFailureAfterSuccess_sameAthlete_nextStepsEmpty() async {
    api.stubbedWhatMatters = [step("1")]
    await sut.loadSummary()
    api.shouldThrowError = true
    await sut.refresh()

    XCTAssertFalse(sut.isPhaseResolved)
    XCTAssertTrue(sut.nextSteps.isEmpty)
  }
}
