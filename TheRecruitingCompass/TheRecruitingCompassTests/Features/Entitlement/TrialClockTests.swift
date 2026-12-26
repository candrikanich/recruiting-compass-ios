import XCTest
@testable import TheRecruitingCompass

/// A plan the server lets write is never blocked by this device's clock or by an old answer (#931).
@MainActor
final class TrialClockTests: XCTestCase {
  nonisolated deinit {}

  private struct Offline: Error {}

  private func plan(_ kind: SubscriptionStatus, trialEndsAt: Date? = nil) -> FamilySubscription {
    FamilySubscription(
      familyUnitId: "fam-1", status: kind, source: "test", trialEndsAt: trialEndsAt, currentPeriodEnd: nil)
  }

  private func loaded(_ service: MockEntitlementService) async -> (EntitlementStore, WriteGate) {
    let store = EntitlementStore(service: service)
    await store.load(familyUnitId: "fam-1")
    let gate = WriteGate()
    gate.attach(to: store, role: { .parent })
    return (store, gate)
  }

  /// To a device three days fast, a trial with two days left ended yesterday.
  func testClockAheadOfARunningTrial_blocksNothing() async {
    let service = MockEntitlementService()
    service.subscription = plan(.trialing, trialEndsAt: Date().addingTimeInterval(-86_400))
    service.canWriteAnswer = true
    let (store, gate) = await loaded(service)
    XCTAssertFalse(store.isReadOnly)
    XCTAssertTrue(store.canWrite)
    XCTAssertEqual(store.planLabel(for: .parent), "Free trial")
    let blocked = await gate.blocksWrite()
    XCTAssertFalse(blocked)
  }

  func testClockBehindAnEndedTrial_isReadOnlyWithNoDaysLeft() async {
    let service = MockEntitlementService()
    service.subscription = plan(.trialing, trialEndsAt: Date().addingTimeInterval(2 * 86_400))
    service.canWriteAnswer = false
    let (store, gate) = await loaded(service)
    XCTAssertTrue(store.isReadOnly)
    XCTAssertNil(store.trialBannerDays)
    XCTAssertNil(store.trialEndsMessage)
    XCTAssertEqual(store.planLabel(for: .parent), "Free trial ended")
    let blocked = await gate.blocksWrite()
    XCTAssertTrue(blocked)
  }

  func testNoAnswerAboutATrial_blocksNothingButExplainsARefusal() async {
    let service = MockEntitlementService()
    service.subscription = plan(.trialing, trialEndsAt: Date().addingTimeInterval(-86_400))
    service.canWriteError = Offline()
    let (store, gate) = await loaded(service)
    XCTAssertFalse(store.isReadOnly)
    XCTAssertNil(store.errorMessage)
    let blocked = await gate.blocksWrite()
    XCTAssertFalse(blocked)
    let explanation = await gate.explanation(for: NothingChangedError())
    XCTAssertEqual(explanation, WriteGate.subscriptionMessage)
  }

  func testOnlyATrialAsksTheServer() async {
    for kind in [SubscriptionStatus.founding, .active, .comp, .readOnly, .unknown] {
      let service = MockEntitlementService()
      service.subscription = plan(kind)
      _ = await loaded(service)
      XCTAssertEqual(service.canWriteCallCount, 0, "\(kind)")
    }
  }

  // MARK: Saving re-reads the plan first

  func testRenewedOnAnotherDevice_theFirstSaveGoesThrough() async {
    let service = MockEntitlementService()
    service.subscription = plan(.readOnly)
    let (_, gate) = await loaded(service)
    service.subscription = plan(.active)
    let blocked = await gate.blocksWrite()
    XCTAssertFalse(blocked)
    XCTAssertFalse(gate.isShowingNotice)
  }

  func testStillReadOnly_blocksAndShowsTheNotice() async {
    let service = MockEntitlementService()
    service.subscription = plan(.readOnly)
    let (_, gate) = await loaded(service)
    let blocked = await gate.blocksWrite()
    XCTAssertTrue(blocked)
    XCTAssertTrue(gate.isShowingNotice)
  }

  func testPlanCannotBeReRead_showsTheNoticeNotSilence() async {
    let service = MockEntitlementService()
    service.subscription = plan(.readOnly)
    let (_, gate) = await loaded(service)
    service.error = Offline()
    let blocked = await gate.blocksWrite()
    XCTAssertTrue(blocked)
    XCTAssertTrue(gate.isShowingNotice)
  }

  func testWritablePlan_savesWithoutReReading() async {
    let service = MockEntitlementService()
    service.subscription = plan(.active)
    let (_, gate) = await loaded(service)
    let blocked = await gate.blocksWrite()
    XCTAssertFalse(blocked)
    XCTAssertEqual(service.requestedFamilyIds.count, 1)
  }

  func testSecondTapDuringTheCheck_neverSavesTwice() async {
    let gate = WriteGate()
    let hold = AsyncGate()
    var readOnly = true
    gate.isReadOnly = { readOnly }
    gate.refresh = { await hold.wait() }
    async let first = gate.blocksWrite()
    while hold.enteredCount == 0 { await Task.yield() }
    let second = await gate.blocksWrite()
    XCTAssertTrue(second)
    readOnly = false
    hold.open()
    let firstBlocked = await first
    XCTAssertFalse(firstBlocked)
  }
}
