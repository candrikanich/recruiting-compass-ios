import XCTest
@testable import TheRecruitingCompass

@MainActor
final class EntitlementStoreTests: XCTestCase {
  nonisolated deinit {}

  private func makeStore(_ sub: FamilySubscription?) -> (EntitlementStore, MockEntitlementService) {
    let mock = MockEntitlementService()
    mock.subscription = sub
    return (EntitlementStore(service: mock), mock)
  }

  private let founding = FamilySubscription(
    familyUnitId: "fam-1", status: .founding, source: "founding", trialEndsAt: nil, currentPeriodEnd: nil
  )

  func test_loadPopulatesSubscriptionAndDerivedState() async {
    let (store, mock) = makeStore(founding)
    XCTAssertFalse(store.hasLoaded)
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(mock.requestedFamilyIds, ["fam-1"])
    XCTAssertEqual(store.subscription, founding)
    XCTAssertTrue(store.canWrite)
    XCTAssertEqual(store.planLabel(for: .parent), "Founding Family — free for life")
    XCTAssertNil(store.errorMessage)
    XCTAssertTrue(store.hasLoaded)
  }

  func test_trialBannerDays_followsCountdownSignal() async {
    let (store, mock) = makeStore(.trialing(daysLeft: 3))
    mock.countdownVisible = true
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(store.trialBannerDays, 3)

    let (held, heldMock) = makeStore(.trialing(daysLeft: 3))
    heldMock.countdownVisible = false
    await held.load(familyUnitId: "fam-1")
    XCTAssertNil(held.trialBannerDays)
  }

  func test_trialEndsMessage_followsCountdownSignal() async {
    let (store, mock) = makeStore(.trialing(daysLeft: 3))
    mock.countdownVisible = true
    await store.load(familyUnitId: "fam-1")
    XCTAssertNotNil(store.trialEndsMessage)

    let (held, heldMock) = makeStore(.trialing(daysLeft: 3))
    heldMock.countdownVisible = false
    await held.load(familyUnitId: "fam-1")
    XCTAssertNil(held.trialEndsMessage)
  }

  // MARK: - Plan screen trial line (parents only, hidden beside a load error, gated like the banner)

  private func loadedStore(_ sub: FamilySubscription, countdownVisible: Bool = true) async -> EntitlementStore {
    let (store, mock) = makeStore(sub)
    mock.countdownVisible = countdownVisible
    await store.load(familyUnitId: "fam-1")
    return store
  }

  func test_planTrialLine_parentSeesDateAndWebsSecondSentence() async throws {
    let store = await loadedStore(.trialing(daysLeft: 14))
    let message = try XCTUnwrap(store.trialEndsMessage)
    XCTAssertEqual(
      store.planTrialLine(for: .parent),
      "\(message) After that, you can still see everything you've added, but editing pauses until you choose a plan."
    )
  }

  func test_planTrialLine_hiddenForAthleteAndMissingRole() async {
    let store = await loadedStore(.trialing(daysLeft: 14))
    XCTAssertNil(store.planTrialLine(for: .player))
    XCTAssertNil(store.planTrialLine(for: nil))
  }

  func test_planTrialLine_hiddenWhileCountdownHeld() async {
    let store = await loadedStore(.trialing(daysLeft: 14), countdownVisible: false)
    XCTAssertNil(store.planTrialLine(for: .parent))
  }

  func test_planTrialLine_neverShownToFoundingFamily() async {
    let store = await loadedStore(founding)
    XCTAssertNil(store.planTrialLine(for: .parent))
  }

  func test_planTrialLine_hiddenAfterAFailedReload() async {
    let (store, mock) = makeStore(.trialing(daysLeft: 14))
    await store.load(familyUnitId: "fam-1")
    XCTAssertNotNil(store.planTrialLine(for: .parent))
    mock.error = URLError(.notConnectedToInternet)
    await store.load(familyUnitId: "fam-1")
    XCTAssertNotNil(store.errorMessage)
    XCTAssertNil(store.planTrialLine(for: .parent))
  }

  func test_trialCountdownVisibleTrue_showsDaysLeft() async {
    let (store, mock) = makeStore(.trialing(daysLeft: 14))
    mock.countdownVisible = true
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(store.planLabel(for: .parent), "Free trial — 14 days left")
    XCTAssertNil(store.trialBannerDays)
  }

  func test_trialCountdownVisibleFalse_hidesDayCountButKeepsWriteAccess() async {
    let (store, mock) = makeStore(.trialing(daysLeft: 14))
    mock.countdownVisible = false
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(store.planLabel(for: .parent), "Free trial")
    XCTAssertTrue(store.canWrite)
  }

  func test_trialCountdownSignalError_fallsBackToCountdown() async {
    struct Missing: Error {}
    let (store, mock) = makeStore(.trialing(daysLeft: 14))
    mock.countdownVisible = false
    mock.countdownError = Missing()
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(store.planLabel(for: .parent), "Free trial — 14 days left")
    XCTAssertNil(store.errorMessage)
  }

  func test_resetRestoresCountdownDefault() async {
    let (store, mock) = makeStore(.trialing(daysLeft: 14))
    mock.countdownVisible = false
    await store.load(familyUnitId: "fam-1")
    store.reset()
    XCTAssertTrue(store.trialCountdownVisible)
  }

  func test_nilFamilyClearsState() async {
    let (store, mock) = makeStore(founding)
    await store.load(familyUnitId: "fam-1")
    await store.load(familyUnitId: nil)
    XCTAssertNil(store.subscription)
    XCTAssertFalse(store.canWrite)
    XCTAssertEqual(store.planLabel(for: .parent), PlanLabel.noFamily)
    XCTAssertEqual(mock.requestedFamilyIds, ["fam-1"])
    XCTAssertTrue(store.hasLoaded)
  }

  func test_nilFamilySetsHasLoadedOnFirstCall() async {
    let (store, _) = makeStore(nil)
    XCTAssertFalse(store.hasLoaded)
    await store.load(familyUnitId: nil)
    XCTAssertTrue(store.hasLoaded)
  }

  func test_missingRowIsUnavailableNotError() async {
    let (store, _) = makeStore(nil)
    await store.load(familyUnitId: "fam-1")
    XCTAssertNil(store.subscription)
    XCTAssertFalse(store.canWrite)
    XCTAssertEqual(store.planLabel(for: .parent), PlanLabel.unavailable)
    XCTAssertNil(store.errorMessage)
    XCTAssertTrue(store.hasLoaded)
  }

  func test_serviceErrorSetsMessageAndClears() async {
    let (store, mock) = makeStore(founding)
    await store.load(familyUnitId: "fam-1")
    mock.error = URLError(.notConnectedToInternet)
    await store.load(familyUnitId: "fam-1")
    XCTAssertNil(store.subscription)
    XCTAssertFalse(store.canWrite)
    XCTAssertNotNil(store.errorMessage)
    XCTAssertTrue(store.hasLoaded)
  }

  // #180: fetchSubscription has no typed error of its own -- assert the raw
  // SDK error's own description never reaches the user-facing errorMessage.
  func test_serviceErrorShowsGenericFriendlyMessageNotRawSDKText() async {
    let (store, mock) = makeStore(nil)
    mock.error = URLError(.notConnectedToInternet)
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(store.errorMessage, "Unable to load your plan. Please try again.")
    XCTAssertFalse(
      store.errorMessage?.localizedCaseInsensitiveContains("internet") ?? true
    )
  }

  func test_resetForgetsThePreviousFamilysPlan() async {
    let (store, _) = makeStore(founding)
    await store.load(familyUnitId: "fam-1")

    store.reset()

    XCTAssertNil(store.subscription)
    XCTAssertNil(store.errorMessage)
    XCTAssertFalse(store.hasLoaded)
    XCTAssertFalse(store.canWrite)
  }

  func test_fetchStartedBeforeResetIsDiscarded() async {
    let (store, mock) = makeStore(founding)
    let gate = AsyncGate()
    mock.fetchGate = { await gate.wait() }

    let staleLoad = Task { await store.load(familyUnitId: "fam-1") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "the gated call never started")
    store.reset()
    gate.open()
    await staleLoad.value

    XCTAssertNil(store.subscription)
    XCTAssertFalse(store.hasLoaded)
    XCTAssertFalse(store.isLoading)
  }
  // App Review rejection (1.0 build 111): a freshly signed-up account with no family yet saw
  // "Plan unavailable", which reads as broken. No family is a setup step, not a failure.
  func test_nilFamilyPromptsSetupInsteadOfUnavailable() async {
    let (store, _) = makeStore(nil)
    await store.load(familyUnitId: nil)
    XCTAssertEqual(store.planLabel(for: .parent), PlanLabel.noFamily)
    XCTAssertNotEqual(store.planLabel(for: .parent), PlanLabel.unavailable)
    XCTAssertNil(store.errorMessage)
  }

  // App Review rejection (1.0 build 111): Settings' `.task` load was still in flight when the
  // reviewer tapped Plan; the push cancelled it after PlanView's own load had succeeded, and the
  // cancellation was reported as "Unable to load your plan" over the good result.
  func test_loadCancelledByNavigationDoesNotClobberNewerSuccessfulLoad() async {
    let (store, mock) = makeStore(founding)
    let gate = AsyncGate(blockedEntries: 1)
    mock.fetchGate = { await gate.wait() }

    let settingsLoad = Task { await store.load(familyUnitId: "fam-1") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered, "the gated call never started")
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(store.subscription, founding)

    settingsLoad.cancel()
    mock.error = URLError(.cancelled)
    gate.open()
    await settingsLoad.value

    XCTAssertEqual(store.subscription, founding)
    XCTAssertEqual(store.planLabel(for: .parent), "Founding Family — free for life")
    XCTAssertNil(store.errorMessage)
    XCTAssertTrue(store.hasLoaded)
    XCTAssertFalse(store.isLoading)
  }

  func test_swiftCancellationErrorIsNotShownAsFailure() async {
    let (store, mock) = makeStore(founding)
    await store.load(familyUnitId: "fam-1")
    mock.error = CancellationError()
    await store.load(familyUnitId: "fam-1")
    XCTAssertEqual(store.subscription, founding)
    XCTAssertNil(store.errorMessage)
    XCTAssertFalse(store.isLoading)
  }

  func test_cancelledFirstLoadLeavesStoreNotYetLoaded() async {
    let (store, mock) = makeStore(founding)
    mock.error = URLError(.cancelled)
    await store.load(familyUnitId: "fam-1")
    XCTAssertNil(store.errorMessage)
    XCTAssertFalse(store.hasLoaded)
    XCTAssertFalse(store.isLoading)
  }
}

extension FamilySubscription {
  /// Ends at noon Eastern `daysLeft` calendar days from today, so the count is exact at any wall-clock time.
  static func trialing(daysLeft: Int) -> FamilySubscription {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TrialCopy.timeZone
    let day = calendar.date(byAdding: .day, value: daysLeft, to: calendar.startOfDay(for: .now))!
    let noon = calendar.date(byAdding: .hour, value: 12, to: day)!
    return FamilySubscription(
      familyUnitId: "fam-1", status: .trialing, source: "trial", trialEndsAt: noon, currentPeriodEnd: nil
    )
  }
}
