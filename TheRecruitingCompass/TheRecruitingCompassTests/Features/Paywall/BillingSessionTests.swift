import XCTest
@testable import TheRecruitingCompass

@MainActor
final class BillingSessionTests: XCTestCase {
  nonisolated deinit {}

  private let uid = "3f2b8c1e-9a4d-4e6f-8b1a-5c7d9e0f1a2b"

  func test_logsInWithTheLowercasedSupabaseUserIdAndNothingElse() async {
    let fake = FakePurchases()
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .parent })
    await session.sync(userId: uid.uppercased())
    XCTAssertEqual(fake.logInCalls, [uid])
    XCTAssertTrue(session.isIdentified(as: uid))
    XCTAssertTrue(session.isIdentified(as: uid.uppercased()))
  }

  func test_notIdentifiedUntilLoginFinishes() async {
    let fake = FakePurchases()
    let gate = AsyncGate()
    fake.logInGate = { _ in await gate.wait() }
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .parent })
    let pending = Task { await session.sync(userId: uid) }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    XCTAssertFalse(session.isIdentified(as: uid))
    gate.open()
    await pending.value
    XCTAssertTrue(session.isIdentified(as: uid))
  }

  func test_aSlowLoginForAnAccountTheUserLeftCannotUnlockTheNextOne() async {
    let fake = FakePurchases()
    let gate = AsyncGate(blockedEntries: 1)
    fake.logInGate = { _ in await gate.wait() }
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .parent })
    let first = Task { await session.sync(userId: "aaaaaaaa-0000-0000-0000-000000000001") }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    await session.sync(userId: "bbbbbbbb-0000-0000-0000-000000000002")
    gate.open()
    await first.value
    XCTAssertFalse(session.isIdentified(as: "aaaaaaaa-0000-0000-0000-000000000001"))
    XCTAssertTrue(session.isIdentified(as: "bbbbbbbb-0000-0000-0000-000000000002"))
  }

  func test_aFailedLoginLeavesPurchasesLocked_andEnsureIdentifiedRetries() async {
    let fake = FakePurchases()
    fake.logInError = FakePurchasesFailure()
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .parent })
    await session.sync(userId: uid)
    XCTAssertFalse(session.isIdentified(as: uid))
    fake.logInError = nil
    let recovered = await session.ensureIdentified(as: uid)
    XCTAssertTrue(recovered)
    XCTAssertEqual(fake.logInCalls.count, 2)
  }

  func test_signOutDetachesTheCustomerAndLocksPurchases() async {
    let fake = FakePurchases()
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .parent })
    await session.sync(userId: uid)
    await session.sync(userId: nil)
    XCTAssertEqual(fake.logOutCount, 1)
    XCTAssertFalse(session.isIdentified(as: uid))
    XCTAssertNil(session.identifiedUserId)
  }

  func test_noUserIsNeverIdentified() async {
    let session = BillingSession(purchases: FakePurchases(), isPaywallEnabled: { true }, role: { .parent })
    XCTAssertFalse(session.isIdentified(as: nil))
    let identified = await session.ensureIdentified(as: nil)
    XCTAssertFalse(identified)
  }

  func test_currentProductIsOnlyReadForAnIdentifiedUser() async {
    let fake = FakePurchases()
    fake.currentProduct = "trc_players_1_annual"
    fake.logInError = FakePurchasesFailure()
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .parent })
    let whileLocked = await session.currentProductId(as: uid)
    XCTAssertNil(whileLocked)
    fake.logInError = nil
    let unlocked = await session.currentProductId(as: uid)
    XCTAssertEqual(unlocked, "trc_players_1_annual")
  }

  // MARK: Parents only (Chris, 2026-11-24): an athlete creates no RevenueCat customer

  func test_anAthleteIsNeverLoggedIn_everyNonParentRole() async {
    for role in [UserRole.player, nil] {
      let fake = FakePurchases()
      let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { role })
      await session.sync(userId: uid)
      XCTAssertEqual(fake.logInCalls, [], "\(String(describing: role))")
      XCTAssertNil(session.identifiedUserId)
      XCTAssertFalse(session.isIdentified(as: uid))
    }
  }

  func test_anAthleteNeverReachesTheSDK_throughEnsureIdentifiedOrCurrentProduct() async {
    let fake = FakePurchases()
    fake.currentProduct = "trc_players_1_annual"
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .player })
    let identified = await session.ensureIdentified(as: uid)
    let product = await session.currentProductId(as: uid)
    XCTAssertFalse(identified)
    XCTAssertNil(product)
    XCTAssertEqual(fake.logInCalls, [])
    XCTAssertEqual(fake.logOutCount, 0, "opening Plan as an athlete must not touch the SDK at all")
  }

  func test_aParentIsStillLoggedIn() async {
    let fake = FakePurchases()
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { .parent })
    await session.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [uid])
  }

  /// A parent signs out and an athlete signs in on the same device: the parent's customer must not stay attached.
  func test_anAthleteSigningInAfterAParentDetachesTheParentsCustomer() async {
    let fake = FakePurchases()
    var role: UserRole? = .parent
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { role })
    await session.sync(userId: uid)
    XCTAssertTrue(session.isIdentified(as: uid))
    role = .player
    await session.sync(userId: "aaaaaaaa-0000-0000-0000-000000000009")
    XCTAssertEqual(fake.logInCalls, [uid])
    XCTAssertEqual(fake.logOutCount, 1)
    XCTAssertNil(session.identifiedUserId)
  }

  /// The profile role loads after sign-in: a parent whose role was missing at first is logged in once it arrives.
  func test_aRoleThatLoadsLaterIsLoggedInThen() async {
    let fake = FakePurchases()
    var role: UserRole?
    let session = BillingSession(purchases: fake, isPaywallEnabled: { true }, role: { role })
    await session.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [])
    role = .parent
    await session.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [uid])
    XCTAssertTrue(session.isIdentified(as: uid))
  }

  // MARK: Nothing to sell, or switched off: the SDK is never reached (ios#541 round 5)

  /// All four combinations of key and kill switch: only "has a key, switch on" may log a parent in.
  func test_aParentIsLoggedInOnlyWithAKeyAndTheKillSwitchOff() async {
    for hasKey in [true, false] {
      for paywallEnabled in [true, false] {
        let fake = FakePurchases()
        fake.hasAPIKey = hasKey
        let session = BillingSession(purchases: fake, isPaywallEnabled: { paywallEnabled }, role: { .parent })
        await session.sync(userId: uid)
        let ensured = await session.ensureIdentified(as: uid)
        let expected = hasKey && paywallEnabled
        let label = "key \(hasKey), paywall \(paywallEnabled)"
        XCTAssertEqual(fake.logInCalls.isEmpty, !expected, label)
        XCTAssertEqual(ensured, expected, label)
        XCTAssertEqual(session.isIdentified(as: uid), expected, label)
      }
    }
  }

  func test_aKillSwitchFlippedAfterLoginKeepsTheNextSyncFromReachingTheSDKAsAParent() async {
    let fake = FakePurchases()
    var enabled = true
    let session = BillingSession(purchases: fake, isPaywallEnabled: { enabled }, role: { .parent })
    await session.sync(userId: uid)
    enabled = false
    await session.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [uid])
    XCTAssertFalse(session.isIdentified(as: uid))
  }

  // MARK: The SDK never starts before the server says the paywall is on (ios#703)

  /// The same initializer the app uses, with a short wait so a test that never gets an answer stays quick.
  private func wired(
    flags: FeatureFlagStore, fake: FakePurchases, flagWait: Duration = .milliseconds(50)
  ) -> BillingSession {
    BillingSession(purchases: fake, flags: flags, flagWait: flagWait, role: { .parent })
  }

  private func freshStore(service: MockFeatureFlagService) -> FeatureFlagStore {
    FeatureFlagStore(service: service, defaults: UserDefaults(suiteName: "Billing-\(UUID())")!)
  }

  func test_theSDKNeverStartsWhenTheServerHasNotAnswered() async {
    let service = MockFeatureFlagService()
    service.delay = .seconds(5)
    let fake = FakePurchases()
    let session = wired(flags: freshStore(service: service), fake: fake)
    await session.sync(userId: uid)
    let ensured = await session.ensureIdentified(as: uid)
    XCTAssertTrue(fake.logInCalls.isEmpty)
    XCTAssertFalse(ensured)
  }

  func test_theSDKNeverStartsWhenTheRefreshFailsWithNothingPersisted() async {
    let service = MockFeatureFlagService()
    service.error = URLError(.notConnectedToInternet)
    let flags = freshStore(service: service)
    await flags.refresh()
    let fake = FakePurchases()
    let session = wired(flags: flags, fake: fake)
    await session.sync(userId: uid)
    XCTAssertTrue(fake.logInCalls.isEmpty)
    XCTAssertFalse(session.isIdentified(as: uid))
  }

  func test_theSDKStartsOnceTheServerAnswersWithoutListingThePaywall() async {
    let flags = freshStore(service: MockFeatureFlagService())
    await flags.refresh()
    let fake = FakePurchases()
    let session = wired(flags: flags, fake: fake)
    await session.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [uid])
  }

  func test_theSDKNeverStartsWhenTheServerListsThePaywall() async {
    let service = MockFeatureFlagService()
    service.disabledKeys = ["paywall"]
    let flags = freshStore(service: service)
    await flags.refresh()
    let fake = FakePurchases()
    let session = wired(flags: flags, fake: fake)
    await session.sync(userId: uid)
    XCTAssertTrue(fake.logInCalls.isEmpty)
  }

  func test_theSDKWaitsForARefreshStillInFlight_thenStartsOnItsAnswer() async {
    let service = MockFeatureFlagService()
    service.delay = .milliseconds(150)
    let flags = freshStore(service: service)
    let fake = FakePurchases()
    let session = wired(flags: flags, fake: fake, flagWait: .seconds(5))
    let refresh = Task { await flags.refresh() }
    await session.sync(userId: uid)
    await refresh.value
    XCTAssertEqual(fake.logInCalls, [uid])
    XCTAssertTrue(session.isIdentified(as: uid))
  }

  func test_theSDKWaitsForARefreshStillInFlight_thenStaysStoppedWhenItListsThePaywall() async {
    let service = MockFeatureFlagService()
    service.delay = .milliseconds(150)
    service.disabledKeys = ["paywall"]
    let flags = freshStore(service: service)
    let fake = FakePurchases()
    let session = wired(flags: flags, fake: fake, flagWait: .seconds(5))
    let refresh = Task { await flags.refresh() }
    await session.sync(userId: uid)
    await refresh.value
    XCTAssertTrue(fake.logInCalls.isEmpty)
  }

  func test_theSDKGivesUpWaitingWhenTheRefreshIsSlowerThanTheWait() async {
    let service = MockFeatureFlagService()
    service.delay = .seconds(5)
    let flags = freshStore(service: service)
    let fake = FakePurchases()
    let session = wired(flags: flags, fake: fake, flagWait: .milliseconds(50))
    let refresh = Task { await flags.refresh() }
    await session.sync(userId: uid)
    refresh.cancel()
    XCTAssertTrue(fake.logInCalls.isEmpty)
    XCTAssertFalse(session.isIdentified(as: uid))
  }

  func test_theAppsDefaultWaitOutlastsASlowRefresh() async {
    let service = MockFeatureFlagService()
    service.delay = .milliseconds(150)
    let flags = freshStore(service: service)
    let fake = FakePurchases()
    let session = BillingSession(purchases: fake, flags: flags, role: { .parent })
    let refresh = Task { await flags.refresh() }
    await session.sync(userId: uid)
    await refresh.value
    XCTAssertEqual(fake.logInCalls, [uid])
  }

  func test_aPersistedAnswerStartsTheSDKOnColdLaunchEvenIfTheRefreshNeverReturns() async {
    let defaults = UserDefaults(suiteName: "Billing-\(UUID())")!
    defaults.set([String](), forKey: FeatureFlagStore.persistedKey)
    let service = MockFeatureFlagService()
    service.delay = .seconds(5)
    let flags = FeatureFlagStore(service: service, defaults: defaults)
    let fake = FakePurchases()
    let session = wired(flags: flags, fake: fake)
    await session.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [uid])
  }

  // MARK: The app's launch wiring: one store, refreshed by the app, read by billing (ios#703)

  private func launch(
    service: MockFeatureFlagService, fake: FakePurchases
  ) -> (flags: FeatureFlagStore, billing: BillingSession) {
    BillingSession.launchDependencies(
      purchases: fake,
      flagService: service,
      defaults: UserDefaults(suiteName: "Launch-\(UUID())")!,
      role: { .parent }
    )
  }

  func test_launchDependencies_refreshingTheReturnedStoreToOn_startsTheSDK() async {
    let service = MockFeatureFlagService()
    let fake = FakePurchases()
    let deps = launch(service: service, fake: fake)
    await deps.flags.refresh()
    await deps.billing.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [uid], "billing must gate on the store the app refreshes")
    XCTAssertEqual(service.fetchCount, 1, "billing must not fetch again after this launch's refresh")
  }

  func test_launchDependencies_refreshingTheReturnedStoreToOff_keepsTheSDKStopped() async {
    let service = MockFeatureFlagService()
    service.disabledKeys = ["paywall"]
    let fake = FakePurchases()
    let deps = launch(service: service, fake: fake)
    await deps.flags.refresh()
    await deps.billing.sync(userId: uid)
    XCTAssertTrue(fake.logInCalls.isEmpty, "billing must gate on the store the app refreshes")
    XCTAssertEqual(service.fetchCount, 1, "the returned store must be built on the given service")
  }

  // MARK: Billing decides on this launch's answer whatever store it holds (ios#703)

  /// Waits until the mock has been asked, so a test can control who starts the fetch.
  private func waitForFetch(_ service: MockFeatureFlagService) async {
    let deadline = ContinuousClock.now + .seconds(2)
    while service.fetchCount == 0, ContinuousClock.now < deadline {
      try? await Task.sleep(for: .milliseconds(5))
    }
  }

  func test_aStoreNobodyRefreshes_isFetchedByBilling_andStartsTheSDKOnItsAnswer() async {
    let service = MockFeatureFlagService()
    let fake = FakePurchases()
    let deps = launch(service: service, fake: fake)
    await deps.billing.sync(userId: uid)
    XCTAssertEqual(fake.logInCalls, [uid])
    XCTAssertEqual(service.fetchCount, 1)
  }

  func test_aStoreNobodyRefreshes_whoseAnswerListsThePaywall_keepsTheSDKStopped() async {
    let service = MockFeatureFlagService()
    service.disabledKeys = ["paywall"]
    let fake = FakePurchases()
    let deps = launch(service: service, fake: fake)
    await deps.billing.sync(userId: uid)
    XCTAssertTrue(fake.logInCalls.isEmpty)
    XCTAssertEqual(service.fetchCount, 1)
  }

  func test_aStoreNobodyRefreshes_whoseFetchFails_keepsTheSDKStopped() async {
    let service = MockFeatureFlagService()
    service.error = URLError(.notConnectedToInternet)
    let fake = FakePurchases()
    let deps = launch(service: service, fake: fake)
    await deps.billing.sync(userId: uid)
    XCTAssertTrue(fake.logInCalls.isEmpty)
    XCTAssertEqual(service.fetchCount, 1)
  }

  func test_theAppsLaunchRefreshThenBilling_shareOneFetch() async {
    let service = MockFeatureFlagService()
    service.delay = .milliseconds(150)
    let fake = FakePurchases()
    let deps = launch(service: service, fake: fake)
    let refresh = Task { await deps.flags.refresh() }
    await waitForFetch(service)
    await deps.billing.sync(userId: uid)
    await refresh.value
    XCTAssertEqual(fake.logInCalls, [uid], "billing must wait for the launch refresh in flight")
    XCTAssertEqual(service.fetchCount, 1)
  }

  func test_billingThenTheAppsLaunchRefresh_shareOneFetch() async {
    let service = MockFeatureFlagService()
    service.delay = .milliseconds(150)
    let fake = FakePurchases()
    let deps = launch(service: service, fake: fake)
    let sync = Task { await deps.billing.sync(userId: uid) }
    await waitForFetch(service)
    await deps.flags.refresh()
    await sync.value
    XCTAssertEqual(fake.logInCalls, [uid])
    XCTAssertEqual(service.fetchCount, 1)
  }

  // MARK: Launch re-claim (web#1984)

  private func claimingSession(role: UserRole?, sender: FakeClaimSender) -> BillingSession {
    let claims = makeClaimService(sender: sender, storeKit: FakeStoreKitTransactions(entitlementIds: ["111"]))
    return BillingSession(purchases: FakePurchases(), claims: claims, isPaywallEnabled: { true }, role: { role })
  }

  func test_launchReclaimsForTheIdentifiedPayer() async {
    let sender = FakeClaimSender()
    let session = claimingSession(role: .parent, sender: sender)
    await session.sync(userId: uid)
    await session.claimUnacknowledgedPurchases(as: uid)
    XCTAssertEqual(sender.sent, ["111"])
  }

  func test_launchNeverReclaimsBeforeTheLoginFinishes() async {
    let sender = FakeClaimSender()
    let session = claimingSession(role: .parent, sender: sender)
    await session.claimUnacknowledgedPurchases(as: uid)
    XCTAssertTrue(sender.sent.isEmpty)
  }

  func test_launchNeverReclaimsForAnAthleteOrASignedOutDevice() async {
    let sender = FakeClaimSender()
    let athlete = claimingSession(role: .player, sender: sender)
    await athlete.sync(userId: uid)
    await athlete.claimUnacknowledgedPurchases(as: uid)
    let parent = claimingSession(role: .parent, sender: sender)
    await parent.sync(userId: nil)
    await parent.claimUnacknowledgedPurchases(as: nil)
    XCTAssertTrue(sender.sent.isEmpty)
  }
}
