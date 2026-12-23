import XCTest
@testable import TheRecruitingCompass

@MainActor
final class FeatureFlagStoreTests: XCTestCase {
  nonisolated deinit {}

  private struct Offline: Error {}

  private var defaults: UserDefaults!

  override func setUp() {
    super.setUp()
    defaults = UserDefaults(suiteName: "FeatureFlagStoreTests-\(UUID().uuidString)")
  }

  override func tearDown() {
    defaults = nil
    super.tearDown()
  }

  /// Every kill switch except `paywall`, which fails closed (ios#703).
  private var openKeys: [FeatureKey] { FeatureKey.allCases.filter { $0 != .paywall } }

  private func makeStore(disabled: [String] = []) -> (FeatureFlagStore, MockFeatureFlagService) {
    let service = MockFeatureFlagService()
    service.disabledKeys = disabled
    return (FeatureFlagStore(service: service, defaults: defaults), service)
  }

  func test_coldLaunch_honoursPersistedDisabledSet_beforeFirstRefresh() async {
    let (first, _) = makeStore(disabled: ["guardian_claim", "athlete_messages"])
    await first.refresh()

    let (relaunched, _) = makeStore()
    XCTAssertFalse(relaunched.isEnabled(.guardianClaim))
    XCTAssertFalse(relaunched.isEnabled(.athleteMessages))
    XCTAssertTrue(relaunched.isEnabled(.familyInvites))
  }

  func test_coldLaunch_withNothingPersisted_failsOpenExceptTheFailClosedKeys() {
    let (store, _) = makeStore()
    openKeys.forEach { XCTAssertTrue(store.isEnabled($0), "\($0)") }
    XCTAssertFalse(store.isEnabled(.paywall))
  }

  func test_persistedSet_isReplacedWhenFeatureTurnedBackOn() async {
    let (first, service) = makeStore(disabled: ["guardian_claim"])
    await first.refresh()
    service.disabledKeys = []
    await first.refresh()

    let (relaunched, _) = makeStore()
    XCTAssertTrue(relaunched.isEnabled(.guardianClaim))
  }

  func test_failedRefresh_keepsPersistedSet() async {
    let (first, _) = makeStore(disabled: ["guardian_claim"])
    await first.refresh()

    let (relaunched, service) = makeStore()
    service.error = Offline()
    await relaunched.refresh()
    XCTAssertFalse(relaunched.isEnabled(.guardianClaim))
  }

  func test_waitForInitialState_returnsAfterFirstRefresh_withFreshServerAnswer() async {
    let (store, _) = makeStore(disabled: ["guardian_claim"])
    XCTAssertFalse(store.hasResolvedInitialState)
    let waiter = Task { await store.waitForInitialState(timeout: .seconds(5)) }
    await store.refresh()
    await waiter.value
    XCTAssertTrue(store.hasResolvedInitialState)
    XCTAssertFalse(store.isEnabled(.guardianClaim))
  }

  func test_waitForInitialState_failsOpenAfterTimeout_whenNoRefreshArrives() async {
    let (store, _) = makeStore()
    let started = ContinuousClock.now
    await store.waitForInitialState(timeout: .milliseconds(100))
    XCTAssertLessThan(ContinuousClock.now - started, .seconds(2))
    XCTAssertFalse(store.hasResolvedInitialState)
    openKeys.forEach { XCTAssertTrue(store.isEnabled($0), "\($0)") }
    XCTAssertFalse(store.isEnabled(.paywall))
  }

  /// Launch, foreground and the billing gate can all ask at once; they share the fetch already running.
  func test_overlappingRefreshes_shareOneFetch() async {
    let (store, service) = makeStore(disabled: ["guardian_claim"])
    service.delay = .milliseconds(100)
    async let first: Void = store.refresh()
    async let second: Void = store.refresh()
    _ = await (first, second)
    XCTAssertEqual(service.fetchCount, 1)
    XCTAssertTrue(store.hasResolvedInitialState)
    XCTAssertFalse(store.isEnabled(.guardianClaim))
  }

  func test_aRefreshAfterTheLastOneFinished_fetchesAgain() async {
    let (store, service) = makeStore()
    await store.refresh()
    service.disabledKeys = ["guardian_claim"]
    await store.refresh()
    XCTAssertEqual(service.fetchCount, 2)
    XCTAssertFalse(store.isEnabled(.guardianClaim))
  }

  func test_waitForInitialState_resolvesEvenWhenRefreshFails() async {
    let (store, service) = makeStore()
    service.error = Offline()
    await store.refresh()
    XCTAssertTrue(store.hasResolvedInitialState)
  }

  func test_beforeAnyRefresh_everyFailOpenKeyIsOn_andThePaywallIsOff() {
    let (store, _) = makeStore(disabled: ["inbound_drafts"])
    openKeys.forEach { XCTAssertTrue(store.isEnabled($0), "\($0)") }
    XCTAssertFalse(store.isEnabled(.paywall))
  }

  func test_emptyList_everythingIsOn() async {
    let (store, _) = makeStore()
    await store.refresh()
    FeatureKey.allCases.forEach { XCTAssertTrue(store.isEnabled($0)) }
  }

  func test_listedKey_isOff_othersStayOn() async {
    let (store, _) = makeStore(disabled: ["guardian_claim"])
    await store.refresh()
    XCTAssertFalse(store.isEnabled(.guardianClaim))
    XCTAssertTrue(store.isEnabled(.inboundDrafts))
    XCTAssertTrue(store.isEnabled(.familyInvites))
    XCTAssertTrue(store.isEnabled(.athleteMessages))
  }

  func test_fetchThrows_failOpenKeysAreOn_andThePaywallStaysOff() async {
    let (store, service) = makeStore()
    service.error = Offline()
    await store.refresh()
    openKeys.forEach { XCTAssertTrue(store.isEnabled($0), "\($0)") }
    XCTAssertFalse(store.isEnabled(.paywall))
  }

  func test_unknownKey_isIgnored() async {
    let (store, _) = makeStore(disabled: ["some_future_feature", "family_invites"])
    await store.refresh()
    XCTAssertFalse(store.isEnabled(.familyInvites))
    XCTAssertTrue(store.isEnabled(.inboundDrafts))
  }

  func test_keyRemovedFromList_turnsBackOn() async {
    let (store, service) = makeStore(disabled: ["athlete_messages"])
    await store.refresh()
    XCTAssertFalse(store.isEnabled(.athleteMessages))
    service.disabledKeys = []
    await store.refresh()
    XCTAssertTrue(store.isEnabled(.athleteMessages))
  }

  func test_failedRefresh_keepsLastKnownState() async {
    let (store, service) = makeStore(disabled: ["athlete_messages"])
    await store.refresh()
    service.error = Offline()
    await store.refresh()
    XCTAssertFalse(store.isEnabled(.athleteMessages))
  }

  // MARK: The paywall kill switch fails closed (ios#703)

  func test_onlyThePaywallFailsClosed() {
    XCTAssertEqual(FeatureKey.allCases.filter(\.failsClosed), [.paywall])
  }

  func test_paywall_isOnOnceTheServerAnswersWithoutListingIt() async {
    let (store, _) = makeStore(disabled: ["guardian_claim"])
    await store.refresh()
    XCTAssertTrue(store.isEnabled(.paywall))
  }

  func test_paywall_isOnAfterAnEmptyServerAnswer() async {
    let (store, _) = makeStore()
    await store.refresh()
    XCTAssertTrue(store.isEnabled(.paywall))
  }

  func test_paywall_isOffWhenTheServerListsIt() async {
    let (store, _) = makeStore(disabled: ["paywall"])
    await store.refresh()
    XCTAssertFalse(store.isEnabled(.paywall))
  }

  func test_paywall_persistedAnswerWithoutIt_enablesItOnColdLaunchBeforeRefresh() async {
    let (first, _) = makeStore(disabled: ["guardian_claim"])
    await first.refresh()
    let (relaunched, _) = makeStore()
    XCTAssertTrue(relaunched.isEnabled(.paywall))
  }

  func test_paywall_persistedEmptyAnswer_enablesItOnColdLaunch() async {
    let (first, _) = makeStore()
    await first.refresh()
    let (relaunched, _) = makeStore()
    XCTAssertTrue(relaunched.isEnabled(.paywall))
  }

  func test_paywall_persistedAnswerListingIt_keepsItOffOnColdLaunch() async {
    let (first, _) = makeStore(disabled: ["paywall"])
    await first.refresh()
    let (relaunched, _) = makeStore()
    XCTAssertFalse(relaunched.isEnabled(.paywall))
  }

  func test_paywall_failedRefreshWithNothingPersisted_staysOff() async {
    let (store, service) = makeStore()
    service.error = Offline()
    await store.refresh()
    XCTAssertTrue(store.hasResolvedInitialState)
    XCTAssertFalse(store.isEnabled(.paywall))
  }

  func test_paywall_failedRefreshAfterASuccess_keepsTheLastAnswer() async {
    let (store, service) = makeStore()
    await store.refresh()
    service.error = Offline()
    await store.refresh()
    XCTAssertTrue(store.isEnabled(.paywall))
  }

  func test_paywall_failedRefreshOnAColdLaunchWithAPersistedAnswer_keepsItOn() async {
    let (first, _) = makeStore()
    await first.refresh()
    let (relaunched, service) = makeStore()
    service.error = Offline()
    await relaunched.refresh()
    XCTAssertTrue(relaunched.isEnabled(.paywall))
  }

  func test_isEnabledOnceResolved_waitsForTheServer_thenReadsIt() async {
    let (store, service) = makeStore()
    let answer = Task { await store.isEnabledOnceResolved(.paywall, timeout: .seconds(5)) }
    await store.refresh()
    let enabled = await answer.value
    XCTAssertTrue(enabled)
    XCTAssertEqual(service.fetchCount, 1)
  }

  /// Billing may hold a store nothing else refreshes; it still decides on this launch's answer (ios#703).
  func test_isEnabledOnceResolved_fetchesForAStoreNobodyRefreshed() async {
    let (store, service) = makeStore(disabled: ["paywall"])
    let enabled = await store.isEnabledOnceResolved(.paywall, timeout: .seconds(5))
    XCTAssertFalse(enabled)
    XCTAssertEqual(service.fetchCount, 1)
    XCTAssertTrue(store.hasResolvedInitialState)
  }

  func test_isEnabledOnceResolved_doesNotFetchAgainAfterThisLaunchsRefresh() async {
    let (store, service) = makeStore()
    await store.refresh()
    let enabled = await store.isEnabledOnceResolved(.paywall, timeout: .seconds(5))
    XCTAssertTrue(enabled)
    XCTAssertEqual(service.fetchCount, 1)
  }

  func test_isEnabledOnceResolved_paywallIsOffWhenTheServerNeverAnswers() async {
    let (store, service) = makeStore()
    service.delay = .seconds(5)
    let enabled = await store.isEnabledOnceResolved(.paywall, timeout: .milliseconds(50))
    XCTAssertFalse(enabled)
  }

  func test_isEnabledOnceResolved_otherKeysStillFailOpenAfterTheTimeout() async {
    let (store, service) = makeStore()
    service.delay = .seconds(5)
    let enabled = await store.isEnabledOnceResolved(.guardianClaim, timeout: .milliseconds(50))
    XCTAssertTrue(enabled)
  }

  func test_keyRawValuesArePermanent() {
    XCTAssertEqual(
      Set(FeatureKey.allCases.map(\.rawValue)),
      [
        "inbound_drafts", "guardian_claim", "family_invites", "athlete_messages", "paywall", "dashboard_summary_rpc",
        "dashboard_bootstrap_embed", "athlete_overview",
        "dashboard_cache", "share_inbox"
      ]
    )
  }
}
