import Foundation
import Testing
@testable import TheRecruitingCompass

/// ios#926: a save built on progress that was never read would send blanks over what the server has.
@Suite("NuxProgressManager — saves held until progress is read")
@MainActor
struct NuxProgressHeldSaveTests {

  private final class ReportedErrors {
    var errors: [Error] = []
  }

  private struct Harness {
    let sut: NuxProgressManager
    let service: MockNuxProgressService
    let reported: ReportedErrors
  }

  private let hiddenAt = Date(timeIntervalSince1970: 1_000)

  private var serverProgress: NuxProgress {
    var value = NuxProgress.empty
    value.completeItem(.firstCoach, now: hiddenAt)
    value.checklist.dismissedAt = hiddenAt
    value.profileCompletion.completedAt = hiddenAt
    value.firstVisits["dashboard"] = hiddenAt
    return value
  }

  private func makeHarness() -> Harness {
    let service = MockNuxProgressService()
    service.stubbedProgress = serverProgress
    let reported = ReportedErrors()
    let sut = NuxProgressManager(
      service: service, roleProvider: { .player }, errorReporter: { reported.errors.append($0) }
    )
    return Harness(sut: sut, service: service, reported: reported)
  }

  private func failLoad(_ rig: Harness, userId: String = "user-a") async {
    rig.service.shouldThrowOnFetch = true
    await rig.sut.load(userId: userId)
    rig.service.shouldThrowOnFetch = false
  }

  private func succeedLoad(_ rig: Harness, userId: String = "user-a") async {
    await rig.sut.load(userId: userId)
    await rig.sut.waitForPendingSaves()
  }

  private func expectServerFieldsKept(in saved: NuxProgress?) {
    #expect(saved?.checklist.dismissedAt == hiddenAt)
    #expect(saved?.profileCompletion.completedAt == hiddenAt)
    #expect(saved?.firstVisits["dashboard"] == hiddenAt)
    #expect(saved?.isItemCompleted(.firstCoach) == true)
  }

  // Timeline, message preview, a queued finished step, and the notifications "Not now".
  @Test(arguments: [NuxChecklistKey.checkTimeline, .previewTemplate, .sport])
  func aStepFinishedAfterAFailedLoadIsShownAndSentOnlyOnceProgressIsRead(key: NuxChecklistKey) async {
    let rig = makeHarness()
    await failLoad(rig)

    rig.sut.completeItem(key)
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress.isItemCompleted(key), "shows at once")
    #expect(rig.service.saveCallCount == 0, "nothing is sent from a blank copy")
    #expect(rig.reported.errors.isEmpty, "waiting is not an error")

    await succeedLoad(rig)

    #expect(rig.service.saveCallCount == 1)
    #expect(rig.service.lastSavedUserId == "user-a")
    #expect(rig.service.lastSavedProgress?.isItemCompleted(key) == true)
    expectServerFieldsKept(in: rig.service.lastSavedProgress)
    #expect(rig.sut.progress == rig.service.lastSavedProgress)
  }

  @Test func aDismissedPromptAfterAFailedLoadIsSentOnTopOfTheServerCopy() async {
    let rig = makeHarness()
    await failLoad(rig)

    rig.sut.dismissPrompt("push_priming")
    await rig.sut.waitForPendingSaves()
    #expect(rig.service.saveCallCount == 0)
    await succeedLoad(rig)

    #expect(rig.service.lastSavedProgress?.dismissals["push_priming"] != nil)
    expectServerFieldsKept(in: rig.service.lastSavedProgress)
  }

  @Test func aChangeMadeWhileLoadingIsShownThenSentOnTopOfTheServerCopy() async {
    let rig = makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.fetchGate = { await gate.wait() }
    let load = Task { await rig.sut.load(userId: "user-a") }
    #expect(await gate.untilEntered())

    rig.sut.completeItem(.checkTimeline)
    await rig.sut.waitForPendingSaves()

    #expect(rig.sut.progress.isItemCompleted(.checkTimeline))
    #expect(rig.service.saveCallCount == 0)

    gate.open()
    await load.value
    #expect(rig.sut.progress.isItemCompleted(.checkTimeline), "the load result does not wipe the waiting change")
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.saveCallCount == 1)
    #expect(rig.service.lastSavedProgress?.isItemCompleted(.checkTimeline) == true)
    expectServerFieldsKept(in: rig.service.lastSavedProgress)
  }

  @Test func aFailedRepeatLoadKeepsTheLastGoodCopy() async {
    let rig = makeHarness()
    await succeedLoad(rig)

    await failLoad(rig)

    #expect(rig.sut.progress == serverProgress)
    #expect(!rig.sut.didLoadFail, "a good copy is on screen, so progress did not fail to load")
    #expect(rig.sut.isLoaded)

    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.saveCallCount == 1)
    expectServerFieldsKept(in: rig.service.lastSavedProgress)
  }

  @Test func aFirstLoadThatFailsIsFlaggedUntilALaterOneSucceeds() async {
    let rig = makeHarness()

    await failLoad(rig)
    #expect(rig.sut.didLoadFail)
    await failLoad(rig)
    #expect(rig.sut.didLoadFail)

    await succeedLoad(rig)
    #expect(!rig.sut.didLoadFail)
  }

  @Test func aBrandNewAccountLoadsAndSavesItsFirstStep() async throws {
    let rig = makeHarness()
    rig.service.stubbedProgress = try JSONDecoder().decode(NuxProgress.self, from: Data("{}".utf8))

    await succeedLoad(rig)
    #expect(!rig.sut.didLoadFail)

    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.saveCallCount == 1)
    #expect(rig.service.lastSavedProgress?.isItemCompleted(.sport) == true)
  }

  @Test func stepsStillQueuedWhenAReloadFailsAreBuiltOnTheGoodCopy() async {
    let rig = makeHarness()
    await succeedLoad(rig)
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }
    rig.service.failingSaveCalls = [1]

    rig.sut.completeItem(.sport)
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.firstSchool)
    await failLoad(rig)
    gate.open()
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.saveCallCount == 2)
    #expect(rig.service.lastSavedProgress?.isItemCompleted(.firstSchool) == true)
    expectServerFieldsKept(in: rig.service.lastSavedProgress)
  }

  @Test func waitingChangesAreSentOnceEachInTheOrderTheyWereMade() async {
    let rig = makeHarness()
    await failLoad(rig)
    rig.sut.completeItem(.sport)
    rig.sut.dismissChecklist()
    rig.sut.resumeChecklist()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }

    await rig.sut.load(userId: "user-a")
    #expect(await gate.untilEntered())
    await rig.sut.load(userId: "user-a")
    rig.sut.completeItem(.firstSchool)
    for _ in 0..<50 { await Task.yield() }
    #expect(rig.service.saveCallCount == 1, "one save at a time")
    gate.open()
    await rig.sut.waitForPendingSaves()

    let sent = rig.service.savedProgresses
    #expect(sent.map { $0.isItemCompleted(.sport) } == [true, true, true, true])
    #expect(sent.map { $0.checklist.dismissedAt == nil } == [false, false, true, true])
    #expect(sent.map { $0.isItemCompleted(.firstSchool) } == [false, false, false, true])
    #expect(rig.sut.progress.checklist.dismissedAt == nil)
  }

  @Test func aWaitingStepTheServerAlreadyHasIsNotSentAgain() async {
    let rig = makeHarness()
    await failLoad(rig)

    rig.sut.completeItem(.firstCoach)
    await succeedLoad(rig)

    #expect(rig.service.saveCallCount == 0)
    #expect(rig.sut.progress == serverProgress)
  }

  @Test func aWaitingFirstVisitDoesNotReplaceTheOneTheServerHas() async {
    let rig = makeHarness()
    await failLoad(rig)

    rig.sut.recordFirstVisit("dashboard")
    await succeedLoad(rig)

    #expect(rig.service.saveCallCount == 0)
    #expect(rig.sut.progress.firstVisits["dashboard"] == hiddenAt)
  }

  // MARK: - waiting changes never cross accounts

  @Test(arguments: ["user-b", "user-a"])
  func waitingChangesAreDroppedOnSignOut(nextUserId: String) async {
    let rig = makeHarness()
    await failLoad(rig)
    rig.sut.completeItem(.sport)

    rig.sut.reset()
    #expect(!rig.sut.didLoadFail, "the last account's failed load is not the next one's")
    await succeedLoad(rig, userId: nextUserId)

    #expect(rig.service.saveCallCount == 0)
    #expect(rig.sut.progress == serverProgress)
  }

  @Test func waitingChangesAreDroppedOnAnAccountSwitchWithoutAReset() async {
    let rig = makeHarness()
    await failLoad(rig)
    rig.sut.completeItem(.sport)

    await succeedLoad(rig, userId: "user-b")

    #expect(rig.service.saveCallCount == 0)
    #expect(rig.sut.progress == serverProgress)
  }

  @Test func aSaveStillInFlightFromTheLastAccountNeverSendsTheNextAccountsChanges() async {
    let rig = makeHarness()
    await succeedLoad(rig)
    let oldSave = AsyncGate()
    let newSave = AsyncGate()
    rig.service.saveGate = { [service = rig.service] in
      await (service.saveCallCount == 1 ? oldSave : newSave).wait()
    }
    rig.sut.completeItem(.sport)
    #expect(await oldSave.untilEntered())
    rig.sut.reset()
    await rig.sut.load(userId: "user-b")
    rig.sut.completeItem(.academics)
    #expect(await newSave.untilEntered())

    oldSave.open()
    for _ in 0..<100 { await Task.yield() }

    #expect(rig.service.saveCallCount == 2, "the old account's queue must not send the new account's save again")
    newSave.open()
    await rig.sut.waitForPendingSaves()
    #expect(rig.service.savedUserIds == ["user-a", "user-b"])
  }

  @Test func theLastAccountsCopyDoesNotCountAsReadForTheNextOne() async {
    let rig = makeHarness()
    await succeedLoad(rig)
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.fetchGate = { await gate.wait() }
    let load = Task { await rig.sut.load(userId: "user-b") }
    #expect(await gate.untilEntered())

    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()
    #expect(rig.service.saveCallCount == 0)

    rig.service.stubbedProgress = .empty
    gate.open()
    await load.value
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.savedUserIds == ["user-b"])
    #expect(rig.service.lastSavedProgress?.checklist.dismissedAt == nil)
  }

  @Test func aLoadThatFinishesAfterAnAccountSwitchSendsNothing() async {
    let rig = makeHarness()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.fetchGate = { await gate.wait() }
    let staleLoad = Task { await rig.sut.load(userId: "user-a") }
    #expect(await gate.untilEntered())
    rig.sut.completeItem(.sport)

    rig.sut.reset()
    await failLoad(rig, userId: "user-b")
    rig.sut.completeItem(.academics)
    gate.open()
    await staleLoad.value
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.saveCallCount == 0, "user-a's result must not release user-b's waiting change")
    await succeedLoad(rig, userId: "user-b")
    #expect(rig.service.savedUserIds == ["user-b"])
    #expect(rig.service.lastSavedProgress?.isItemCompleted(.sport) == false)
    #expect(rig.service.lastSavedProgress?.isItemCompleted(.academics) == true)
  }
}
