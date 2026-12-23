import Foundation
import Testing
@testable import TheRecruitingCompass

/// ios#729: a failed save rolls back, saves are serial, and a save never outlives the session that asked for it.
@Suite("NuxProgressManager — save rollback and lifecycle")
@MainActor
struct NuxProgressSaveLifecycleTests {

  private final class ReportedErrors {
    var errors: [Error] = []
  }

  private struct Harness {
    let sut: NuxProgressManager
    let service: MockNuxProgressService
    let reported: ReportedErrors
  }

  private func makeHarness(loaded: NuxProgress = .empty, userId: String = "user-a") async -> Harness {
    let service = MockNuxProgressService()
    service.stubbedProgress = loaded
    let reported = ReportedErrors()
    let sut = NuxProgressManager(
      service: service, roleProvider: { .player }, errorReporter: { reported.errors.append($0) }
    )
    await sut.load(userId: userId)
    return Harness(sut: sut, service: service, reported: reported)
  }

  /// Sign-out abandons the old save queue, so `waitForPendingSaves` cannot see its tail; let the main actor drain.
  private func settle() async {
    for _ in 0..<100 { await Task.yield() }
  }

  private func progress(completing keys: NuxChecklistKey...) -> NuxProgress {
    var value = NuxProgress.empty
    keys.forEach { value.completeItem($0) }
    return value
  }

  // MARK: - rollback restores the exact previous state

  @Test func failedCompleteItemRestoresThePreviousProgressExactly() async {
    let before = progress(completing: .sport)
    let rig = await makeHarness(loaded: before)
    rig.service.shouldThrowOnSave = true

    rig.sut.completeItem(.firstSchool)
    #expect(rig.sut.progress.isItemCompleted(.firstSchool), "the UI answers before the server does")
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress == before)
  }

  @Test func failedDismissChecklistRestoresThePreviousProgress() async {
    let rig = await makeHarness()
    rig.service.shouldThrowOnSave = true

    rig.sut.dismissChecklist()
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress == .empty)
  }

  @Test func failedResumeChecklistKeepsTheDismissal() async {
    var dismissed = NuxProgress.empty
    dismissed.checklist.dismissedAt = Date(timeIntervalSince1970: 1_000)
    let rig = await makeHarness(loaded: dismissed)
    rig.service.shouldThrowOnSave = true

    rig.sut.resumeChecklist()
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress == dismissed)
  }

  @Test func failedPromptFirstVisitAndProfileSavesRestoreThePreviousProgress() async {
    let rig = await makeHarness()
    rig.service.shouldThrowOnSave = true

    rig.sut.dismissPrompt("invite_nag")
    rig.sut.recordFirstVisit("dashboard")
    rig.sut.updateProfileCompletion(percentage: 1.0)
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress == .empty)
  }

  @Test func failedHeldSaveRollsBackToWhatTheServerHad() async {
    let service = MockNuxProgressService()
    service.shouldThrowOnFetch = true
    let sut = NuxProgressManager(service: service, roleProvider: { .player }, errorReporter: { _ in })
    await sut.load(userId: "user-a")
    sut.completeItem(.sport)
    var server = NuxProgress.empty
    server.checklist.dismissedAt = Date(timeIntervalSince1970: 1_000)
    service.stubbedProgress = server
    service.shouldThrowOnFetch = false
    service.shouldThrowOnSave = true

    await sut.load(userId: "user-a")
    await sut.waitForPendingSaves()

    #expect(service.saveCallCount == 1)
    #expect(sut.progress == server)
  }

  // MARK: - overlapping saves

  @Test func savesRunOneAtATimeAndTheSecondDoesNotStartUntilTheFirstReturns() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.firstSchool)
    for _ in 0..<50 { await Task.yield() }
    #expect(rig.service.saveCallCount == 1)

    gate.open()
    await rig.sut.waitForPendingSaves()
    #expect(rig.service.saveCallCount == 2)
  }

  @Test func earlierFailureThenLaterSuccessKeepsTheLaterItemAndDropsTheFailedOne() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }
    rig.service.failingSaveCalls = [1]

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.firstSchool)
    gate.open()
    await rig.sut.waitForPendingSaves()

    #expect(!rig.sut.progress.isItemCompleted(.sport))
    #expect(rig.sut.progress.isItemCompleted(.firstSchool))
    #expect(rig.service.savedProgresses.last?.isItemCompleted(.sport) == false,
      "the later save is built on what the server confirmed, so it never smuggles the failed item in")
    #expect(rig.service.savedProgresses.last?.isItemCompleted(.firstSchool) == true)
  }

  @Test func eachSaveCarriesOnlyItsOwnChangeOnTopOfTheConfirmedState() async {
    let rig = await makeHarness()

    rig.sut.completeItem(.sport)
    rig.sut.completeItem(.firstSchool)
    await rig.sut.waitForPendingSaves()

    let sent = rig.service.savedProgresses
    #expect(sent.count == 2)
    #expect(sent.first?.isItemCompleted(.sport) == true)
    #expect(sent.first?.isItemCompleted(.firstSchool) == false, "the second change is not smuggled into the first save")
    #expect(sent.last?.isItemCompleted(.sport) == true)
    #expect(sent.last?.isItemCompleted(.firstSchool) == true)
  }

  @Test func earlierSuccessThenLaterFailureRollsBackOnlyTheLaterItem() async {
    let rig = await makeHarness()
    rig.service.failingSaveCalls = [2]
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.firstSchool)
    gate.open()
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress.isItemCompleted(.sport), "rolling back must not undo an earlier confirmed save")
    #expect(!rig.sut.progress.isItemCompleted(.firstSchool))
  }

  @Test func failureKeepsTheSavesStillWaitingBehindIt() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }
    rig.service.failingSaveCalls = [1]

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.firstSchool)
    rig.sut.dismissChecklist()
    #expect(rig.sut.progress.isItemCompleted(.firstSchool), "queued work stays on screen while an earlier save fails")
    gate.open()
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress.checklist.dismissedAt != nil)
    #expect(rig.sut.progress.isItemCompleted(.firstSchool))
  }

  @Test func aLoadFinishingWhileASaveIsInFlightKeepsTheUnsavedChange() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    await rig.sut.load(userId: "user-a")

    #expect(rig.sut.progress.isItemCompleted(.sport))
    gate.open()
    await rig.sut.waitForPendingSaves()
  }

  // MARK: - sign-out and account switch while a save is in flight

  @Test func failureAfterSignOutAndSignInAsSomeoneElseLeavesTheNewAccountUntouched() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }
    rig.service.failingSaveCalls = [1]

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.reset()
    let userB = progress(completing: .firstSchool)
    rig.service.stubbedProgress = userB
    await rig.sut.load(userId: "user-b")
    gate.open()
    await settle()

    #expect(rig.sut.progress == userB)
    #expect(rig.reported.errors.isEmpty, "a save for a signed-out account is not this session's failure")
  }

  @Test func successAfterSignOutDoesNotTouchTheNewAccount() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.reset()
    let userB = progress(completing: .firstSchool)
    rig.service.stubbedProgress = userB
    await rig.sut.load(userId: "user-b")
    gate.open()
    await settle()
    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress.isItemCompleted(.firstSchool))
    let indexForB = rig.service.savedUserIds.lastIndex(of: "user-b")
    let lastForB = indexForB.map { rig.service.savedProgresses[$0] }
    #expect(lastForB?.isItemCompleted(.firstSchool) == true,
      "user-b's next save builds on user-b's progress, not user-a's confirmed state")
  }

  @Test func signingBackInAsTheSameAccountIgnoresTheOldSessionsSuccess() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.reset()
    rig.service.stubbedProgress = progress(completing: .academics)
    await rig.sut.load(userId: "user-a")
    gate.open()
    await settle()
    rig.sut.completeItem(.firstSchool)
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.savedProgresses.last?.isItemCompleted(.academics) == true,
      "the old session's success must not replace the state the new session loaded")
    #expect(rig.sut.progress.isItemCompleted(.academics))
  }

  @Test func savesQueuedBehindAnInFlightSaveAreDroppedOnSignOut() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.firstSchool)
    rig.sut.reset()
    await rig.sut.load(userId: "user-b")
    gate.open()
    await settle()

    #expect(rig.service.saveCallCount == 1, "the queued save for user-a must never be sent")
    #expect(rig.service.savedUserIds == ["user-a"])
  }

  @Test func switchingAccountsWithoutAResetStillDropsTheOldAccountsSaves() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }
    rig.service.failingSaveCalls = [1]

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.firstSchool)
    let userB = progress(completing: .academics)
    rig.service.stubbedProgress = userB
    await rig.sut.load(userId: "user-b")
    gate.open()
    await settle()

    #expect(rig.sut.progress == userB)
    #expect(rig.service.savedUserIds == ["user-a"])
  }

  @Test func newAccountSavesDoNotWaitBehindAHungSaveFromTheOldOne() async {
    let rig = await makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.reset()
    await rig.sut.load(userId: "user-b")
    rig.sut.completeItem(.firstSchool)
    while rig.service.saveCallCount < 2 { await Task.yield() }

    #expect(rig.service.savedUserIds == ["user-a", "user-b"])
    gate.open()
    await settle()
  }

  // MARK: - error reporting

  @Test func serverErrorIsReportedOnce() async {
    let rig = await makeHarness()
    rig.service.mockError = NuxProgressAPIError.serverError(503)
    rig.service.shouldThrowOnSave = true

    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()

    #expect(rig.reported.errors.count == 1)
    #expect((rig.reported.errors.first as? NuxProgressAPIError).map { "\($0)" } == "serverError(503)")
  }

  @Test func cancellationRollsBackButIsNotReported() async {
    for error in [CancellationError() as Error, URLError(.cancelled)] {
      let rig = await makeHarness()
      rig.service.mockError = error
      rig.service.shouldThrowOnSave = true

      rig.sut.completeItem(.sport)
      await rig.sut.waitForPendingSaves()

      #expect(rig.sut.progress == .empty)
      #expect(rig.reported.errors.isEmpty)
    }
  }

  // MARK: - the service never writes under a different account

  @Test func sessionMatchIgnoresCaseAndRejectsAnotherUser() {
    let id = UUID()
    #expect(NuxProgressAPIError.session(id, belongsTo: id.uuidString.lowercased()))
    #expect(NuxProgressAPIError.session(id, belongsTo: id.uuidString))
    #expect(!NuxProgressAPIError.session(id, belongsTo: UUID().uuidString))
    #expect(!NuxProgressAPIError.session(id, belongsTo: ""))
  }
}
