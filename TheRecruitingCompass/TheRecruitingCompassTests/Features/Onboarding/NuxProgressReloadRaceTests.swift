import Foundation
import Testing
@testable import TheRecruitingCompass

/// ios#934: a repeat load can read the row before a save lands and return after it.
/// The mock's saves never change `stubbedProgress`, so every held fetch returns such a stale copy.
@Suite("NuxProgressManager — a repeat load alongside a save")
@MainActor
struct NuxProgressReloadRaceTests {

  struct Order: CustomTestStringConvertible, Sendable {
    let saveStartsFirst: Bool
    let saveFinishesFirst: Bool

    static let all = [true, false].flatMap { starts in
      [true, false].map { Order(saveStartsFirst: starts, saveFinishesFirst: $0) }
    }

    var testDescription: String {
      "save starts \(saveStartsFirst ? "before" : "during") the reload, "
        + "\(saveFinishesFirst ? "save" : "reload") finishes first"
    }
  }

  private final class ReportedErrors {
    var errors: [Error] = []
  }

  private struct Harness {
    let sut: NuxProgressManager
    let service: MockNuxProgressService
    let reported: ReportedErrors
  }

  private struct Reload {
    let gate: AsyncGate
    let task: Task<Void, Never>

    @MainActor func finish() async {
      gate.open()
      await task.value
    }
  }

  private let seenAt = Date(timeIntervalSince1970: 1_000)

  private var serverProgress: NuxProgress {
    var value = NuxProgress.empty
    value.completeItem(.firstCoach, now: seenAt)
    return value
  }

  /// What the server holds after something else added to it.
  private var newerServerProgress: NuxProgress {
    var value = serverProgress
    value.firstVisits["timeline"] = seenAt
    return value
  }

  private func makeHarness() async -> Harness {
    let service = MockNuxProgressService()
    service.stubbedProgress = serverProgress
    let reported = ReportedErrors()
    let sut = NuxProgressManager(
      service: service, roleProvider: { .player }, errorReporter: { reported.errors.append($0) }
    )
    await sut.load(userId: "user-a")
    return Harness(sut: sut, service: service, reported: reported)
  }

  private func startReload(_ rig: Harness) async -> Reload {
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.fetchGate = { await gate.wait() }
    let task = Task { await rig.sut.load(userId: "user-a") }
    #expect(await gate.untilEntered())
    return Reload(gate: gate, task: task)
  }

  private func holdFirstSave(_ rig: Harness) -> AsyncGate {
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.saveGate = { await gate.wait() }
    return gate
  }

  /// Hides the steps with the save held, overlapping a reload in the given order.
  private func hideAlongsideAReload(_ rig: Harness, _ order: Order, reloadReturns: NuxProgress) async {
    let save = holdFirstSave(rig)
    var reload: Reload?
    if order.saveStartsFirst {
      rig.sut.dismissChecklist()
      #expect(await save.untilEntered())
    }
    rig.service.stubbedProgress = reloadReturns
    reload = await startReload(rig)
    if !order.saveStartsFirst {
      rig.sut.dismissChecklist()
      #expect(await save.untilEntered(), "a slow reload does not hold the save back")
    }

    if order.saveFinishesFirst {
      save.open()
      await rig.sut.waitForPendingSaves()
      await reload?.finish()
    } else {
      await reload?.finish()
      #expect(rig.sut.progress.checklist.dismissedAt != nil, "the waiting change stays on screen")
      save.open()
    }
    await rig.sut.waitForPendingSaves()
  }

  @Test(arguments: Order.all)
  func aSuccessfulSaveIsNotUndoneByTheReload(order: Order) async {
    let rig = await makeHarness()

    await hideAlongsideAReload(rig, order, reloadReturns: serverProgress)

    let hiddenAt = rig.service.savedProgresses.first?.checklist.dismissedAt
    #expect(hiddenAt != nil)
    #expect(rig.sut.progress.checklist.dismissedAt == hiddenAt, "stays hidden on screen")
    #expect(rig.service.saveCallCount == 1, "sent once")

    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.lastSavedProgress?.checklist.dismissedAt == hiddenAt, "stays hidden in the next save")
  }

  @Test(arguments: Order.all)
  func aFailedSaveRollsBackOnlyItself(order: Order) async {
    let rig = await makeHarness()
    rig.service.failingSaveCalls = [1]

    await hideAlongsideAReload(rig, order, reloadReturns: newerServerProgress)

    #expect(rig.sut.progress == newerServerProgress)
    #expect(rig.reported.errors.count == 1)
    #expect(rig.service.saveCallCount == 1, "sent once")

    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.lastSavedProgress?.checklist.dismissedAt == nil)
    #expect(rig.service.lastSavedProgress?.firstVisits == newerServerProgress.firstVisits)
  }

  @Test func aFailureAfterASuccessInTheSameReloadKeepsTheSuccess() async {
    let rig = await makeHarness()
    rig.service.failingSaveCalls = [2]
    let reload = await startReload(rig)

    rig.sut.completeItem(.sport)
    rig.sut.completeItem(.academics)
    await rig.sut.waitForPendingSaves()
    await reload.finish()

    #expect(rig.sut.progress.isItemCompleted(.sport))
    #expect(!rig.sut.progress.isItemCompleted(.academics))
    #expect(rig.service.saveCallCount == 2)
  }

  /// The value ends where it started, so only the fact that saves landed marks the reload as old.
  @Test func hidingThenShowingAgainDuringAReloadStaysShown() async {
    let rig = await makeHarness()
    var hidden = serverProgress
    hidden.checklist.dismissedAt = seenAt
    rig.service.stubbedProgress = hidden
    let reload = await startReload(rig)

    rig.sut.dismissChecklist()
    rig.sut.resumeChecklist()
    await rig.sut.waitForPendingSaves()
    await reload.finish()

    #expect(rig.sut.progress.checklist.dismissedAt == nil)
  }

  @Test func aReloadWithNoSaveAlongsideItTakesTheServersCopy() async {
    let rig = await makeHarness()
    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()

    rig.service.stubbedProgress = newerServerProgress
    await rig.sut.load(userId: "user-a")

    #expect(rig.sut.progress == newerServerProgress)
  }

  @Test func theReloadAfterAnOverlappingOneTakesTheServersCopy() async {
    let rig = await makeHarness()
    let reload = await startReload(rig)
    rig.sut.completeItem(.sport)
    await rig.sut.waitForPendingSaves()
    await reload.finish()

    rig.service.stubbedProgress = newerServerProgress
    await rig.sut.load(userId: "user-a")

    #expect(rig.sut.progress == newerServerProgress)
  }

  @Test func aFailedReloadAlongsideASaveLosesAndRepeatsNothing() async {
    let rig = await makeHarness()
    let save = holdFirstSave(rig)
    let reload = await startReload(rig)
    rig.sut.dismissChecklist()
    rig.sut.completeItem(.sport)
    #expect(await save.untilEntered())

    rig.service.shouldThrowOnFetch = true
    await reload.finish()
    save.open()
    await rig.sut.waitForPendingSaves()

    #expect(rig.service.saveCallCount == 2)
    #expect(rig.service.lastSavedProgress?.checklist.dismissedAt != nil)
    #expect(rig.sut.progress == rig.service.lastSavedProgress)
  }

  @Test func theLastAccountsFailedLoadSaysNothingAboutTheNextAccounts() async {
    let rig = await makeHarness()
    let reload = await startReload(rig)
    rig.sut.reset()

    rig.service.shouldThrowOnFetch = true
    await reload.finish()

    #expect(!rig.sut.isLoaded)
    #expect(!rig.sut.didLoadFail)
    #expect(rig.sut.progress == .empty)
  }

  /// The last account's save landing must not make the next account's first read look old.
  @Test func theLastAccountsSaveDoesNotDiscardTheNextAccountsLoad() async {
    let rig = await makeHarness()
    let save = holdFirstSave(rig)
    rig.sut.completeItem(.sport)
    #expect(await save.untilEntered())
    rig.sut.reset()
    let gate = AsyncGate(blockedEntries: 1)
    rig.service.fetchGate = { await gate.wait() }
    rig.service.stubbedProgress = newerServerProgress
    let load = Task { await rig.sut.load(userId: "user-b") }
    #expect(await gate.untilEntered())

    save.open()
    for _ in 0..<100 { await Task.yield() }
    gate.open()
    await load.value

    #expect(rig.sut.progress == newerServerProgress)
    rig.sut.completeItem(.academics)
    await rig.sut.waitForPendingSaves()
    #expect(rig.service.savedUserIds == ["user-a", "user-b"])
  }
}
