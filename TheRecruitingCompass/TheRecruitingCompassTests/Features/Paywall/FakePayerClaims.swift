import Foundation
@testable import TheRecruitingCompass

/// Answers each claim from `results` in order, then repeats the last one. Records every id it was sent.
final class FakeClaimSender: PayerClaimSending, @unchecked Sendable {
  private let lock = NSLock()
  private var _sent: [String] = []
  var results: [Result<Void, PayerClaimError>] = [.success(())]

  private var _userIds: [String] = []

  var sent: [String] { lock.withLock { _sent } }
  var sentUserIds: [String] { lock.withLock { _userIds } }

  func claim(originalTransactionId: String, userId: String) async throws {
    let result: Result<Void, PayerClaimError> = lock.withLock {
      _sent.append(originalTransactionId)
      _userIds.append(userId)
      return results[min(_sent.count, results.count) - 1]
    }
    try result.get()
  }
}

struct FakeStoreKitTransactions: StoreKitTransactionSource {
  var latestByProduct: [String: String] = [:]
  var entitlementIds: [String] = []

  func originalTransactionId(forProductId productId: String) async -> String? { latestByProduct[productId] }
  func currentEntitlementOriginalIds() async -> [String] { entitlementIds }
}

final class SleepRecorder: @unchecked Sendable {
  private let lock = NSLock()
  private var _waits: [Duration] = []
  var waits: [Duration] { lock.withLock { _waits } }
  func record(_ duration: Duration) { lock.withLock { _waits.append(duration) } }
}

func makeClaimService(
  sender: FakeClaimSender,
  storeKit: FakeStoreKitTransactions = FakeStoreKitTransactions(),
  defaults: UserDefaults = UserDefaults(suiteName: "PayerClaims-\(UUID())")!,
  sleeps: SleepRecorder = SleepRecorder()
) -> PayerClaimService {
  PayerClaimService(
    sender: sender, storeKit: storeKit, defaults: defaults,
    backoff: [.seconds(1), .seconds(2), .seconds(4)], sleep: { sleeps.record($0) }
  )
}
