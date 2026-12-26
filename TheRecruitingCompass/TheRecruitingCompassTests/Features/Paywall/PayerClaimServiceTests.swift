import StoreKit
import XCTest
@testable import TheRecruitingCompass

final class PayerClaimServiceTests: XCTestCase {
  private let payer = "3f2b8c1e-9a4d-4e6f-8b1a-5c7d9e0f1a2b"
  private let product = "trc_players_1_annual"

  private func storeKit(_ id: String = "2000000111") -> FakeStoreKitTransactions {
    FakeStoreKitTransactions(latestByProduct: ["trc_players_1_annual": id], entitlementIds: [id])
  }

  func test_aPurchaseIsClaimedWithTheTransactionIdFromStoreKit() async {
    let sender = FakeClaimSender()
    let service = makeClaimService(sender: sender, storeKit: storeKit("2000000111"))
    let acknowledged = await service.claimPurchase(productId: product, userId: payer)
    XCTAssertTrue(acknowledged)
    XCTAssertEqual(sender.sent, ["2000000111"])
  }

  func test_aServerFailureIsRetriedWithBackoffUntilItAnswers() async {
    let sender = FakeClaimSender()
    sender.results = [.failure(.transient), .failure(.transient), .success(())]
    let sleeps = SleepRecorder()
    let service = makeClaimService(sender: sender, storeKit: storeKit(), sleeps: sleeps)
    let acknowledged = await service.claimPurchase(productId: product, userId: payer)
    XCTAssertTrue(acknowledged)
    XCTAssertEqual(sender.sent.count, 3)
    XCTAssertEqual(sleeps.waits, [.seconds(1), .seconds(2)])
  }

  func test_aClaimThatNeverGetsThroughIsNotAcknowledged() async {
    let sender = FakeClaimSender()
    sender.results = [.failure(.transient)]
    let service = makeClaimService(sender: sender, storeKit: storeKit())
    let acknowledged = await service.claimPurchase(productId: product, userId: payer)
    XCTAssertFalse(acknowledged)
    XCTAssertEqual(sender.sent.count, 4)
  }

  func test_aRefusedClaimIsNotRetried() async {
    let sender = FakeClaimSender()
    sender.results = [.failure(.rejected(400))]
    let sleeps = SleepRecorder()
    let service = makeClaimService(sender: sender, storeKit: storeKit(), sleeps: sleeps)
    let acknowledged = await service.claimPurchase(productId: product, userId: payer)
    XCTAssertFalse(acknowledged)
    XCTAssertEqual(sender.sent.count, 1)
    XCTAssertTrue(sleeps.waits.isEmpty)
  }

  func test_aPurchaseStoreKitCannotShowIsNeverClaimedFromAnywhereElse() async {
    let sender = FakeClaimSender()
    let service = makeClaimService(sender: sender, storeKit: FakeStoreKitTransactions())
    let acknowledged = await service.claimPurchase(productId: product, userId: payer)
    XCTAssertFalse(acknowledged)
    XCTAssertTrue(sender.sent.isEmpty)
  }

  func test_launchReclaimSendsOnlyWhatTheServerHasNotAcknowledged() async {
    let sender = FakeClaimSender()
    let kit = FakeStoreKitTransactions(entitlementIds: ["111", "222"])
    let service = makeClaimService(sender: sender, storeKit: kit)
    let first = await service.claimUnacknowledged(userId: payer)
    XCTAssertTrue(first)
    XCTAssertEqual(sender.sent, ["111", "222"])
    let second = await service.claimUnacknowledged(userId: payer)
    XCTAssertTrue(second)
    XCTAssertEqual(sender.sent, ["111", "222"])
  }

  func test_aClaimLostAtLaunchIsSentAgainNextLaunch() async {
    let sender = FakeClaimSender()
    sender.results = [.failure(.transient)]
    let defaults = UserDefaults(suiteName: "PayerClaims-\(UUID())")!
    let kit = FakeStoreKitTransactions(entitlementIds: ["111"])
    let first = await makeClaimService(sender: sender, storeKit: kit, defaults: defaults)
      .claimUnacknowledged(userId: payer)
    XCTAssertFalse(first)
    sender.results = [.success(())]
    let relaunch = await makeClaimService(sender: sender, storeKit: kit, defaults: defaults)
      .claimUnacknowledged(userId: payer)
    XCTAssertTrue(relaunch)
    XCTAssertEqual(sender.sent.last, "111")
    XCTAssertEqual(sender.sent.count, 5)
  }

  func test_anotherUsersAcknowledgementDoesNotCoverThisUser() async {
    let sender = FakeClaimSender()
    let kit = FakeStoreKitTransactions(entitlementIds: ["111"])
    let service = makeClaimService(sender: sender, storeKit: kit)
    await service.claimUnacknowledged(userId: "aaaaaaaa-0000-0000-0000-000000000001")
    await service.claimUnacknowledged(userId: "bbbbbbbb-0000-0000-0000-000000000002")
    XCTAssertEqual(sender.sent, ["111", "111"])
  }

  func test_everyAttemptIsMadeForTheAccountThatStartedIt() async {
    let sender = FakeClaimSender()
    sender.results = [.failure(.transient), .success(())]
    let service = makeClaimService(sender: sender, storeKit: storeKit())
    _ = await service.claimPurchase(productId: product, userId: payer)
    XCTAssertEqual(sender.sentUserIds, [payer, payer])
  }
}

final class PayerClaimShippedBehaviorTests: XCTestCase {
  func test_theShippedBackoffWaitsOneTwoFourSeconds() async {
    let sender = FakeClaimSender()
    sender.results = [.failure(.transient)]
    let sleeps = SleepRecorder()
    let service = PayerClaimService(
      sender: sender,
      storeKit: FakeStoreKitTransactions(latestByProduct: ["p": "1"]),
      defaults: UserDefaults(suiteName: "PayerClaims-\(UUID())")!,
      sleep: { sleeps.record($0) }
    )
    _ = await service.claimPurchase(productId: "p", userId: "u")
    XCTAssertEqual(sleeps.waits, [.seconds(1), .seconds(2), .seconds(4)])
  }

  func test_onlyAVerifiedStoreKitResultIsEverClaimed() {
    let unverified = VerificationResult<Int>.unverified(7, .invalidSignature)
    XCTAssertNil(LiveStoreKitTransactions.verifiedPayload(unverified))
    XCTAssertEqual(LiveStoreKitTransactions.verifiedPayload(VerificationResult<Int>.verified(7)), 7)
    XCTAssertNil(LiveStoreKitTransactions.verifiedPayload(Optional<VerificationResult<Int>>.none))
  }
}
