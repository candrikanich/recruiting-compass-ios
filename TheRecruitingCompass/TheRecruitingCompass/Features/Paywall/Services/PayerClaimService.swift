import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "PayerClaim")

/// Sends the payer's claim for each App Store transaction (web#1936) and keeps sending it until the server has
/// acknowledged it: the webhook binds a purchase only once the claim arrives (web#1984), so a claim lost to a crash
/// or a dropped connection would leave the payer paid and unbound. `UserDefaults` is thread-safe, hence unchecked.
final class PayerClaimService: @unchecked Sendable {
  private let sender: any PayerClaimSending
  private let storeKit: any StoreKitTransactionSource
  private let defaults: UserDefaults
  private let backoff: [Duration]
  private let sleep: @Sendable (Duration) async -> Void

  static let defaultBackoff: [Duration] = [.seconds(1), .seconds(2), .seconds(4)]

  /// `backoff` holds the wait before each retry, so a claim is attempted `backoff.count + 1` times.
  init(
    sender: any PayerClaimSending = PayerClaimClient(),
    storeKit: any StoreKitTransactionSource = LiveStoreKitTransactions(),
    defaults: UserDefaults = .standard,
    backoff: [Duration] = PayerClaimService.defaultBackoff,
    sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
  ) {
    self.sender = sender
    self.storeKit = storeKit
    self.defaults = defaults
    self.backoff = backoff
    self.sleep = sleep
  }

  /// Claims the purchase StoreKit just completed for `productId`. False means the server has not acknowledged it
  /// (no transaction to claim, or the claim kept failing): the caller must show a state the payer can retry from.
  func claimPurchase(productId: String, userId: String) async -> Bool {
    guard let id = await storeKit.originalTransactionId(forProductId: productId) else {
      logger.error("No verified StoreKit transaction to claim for a completed purchase")
      return false
    }
    return await claim(id, userId: userId)
  }

  /// Re-sends the claim for every entitled transaction the server has not acknowledged. False when any is still
  /// unacknowledged afterwards. Safe to run on every launch: claims are idempotent and acknowledged ids are skipped.
  @discardableResult
  func claimUnacknowledged(userId: String) async -> Bool {
    var allAcknowledged = true
    for id in await storeKit.currentEntitlementOriginalIds() where !isAcknowledged(id, userId: userId) {
      if await !claim(id, userId: userId) { allAcknowledged = false }
    }
    return allAcknowledged
  }

  private func claim(_ id: String, userId: String) async -> Bool {
    for attempt in 0...backoff.count {
      if attempt > 0 { await sleep(backoff[attempt - 1]) }
      do {
        try await sender.claim(originalTransactionId: id, userId: userId)
        acknowledge(id, userId: userId)
        return true
      } catch let error as PayerClaimError where !error.isRetryable {
        logger.error("Claim refused: \(String(describing: error), privacy: .public)")
        return false
      } catch {
        continue
      }
    }
    logger.error("Claim not acknowledged after \(self.backoff.count + 1) attempts")
    return false
  }

  private func key(_ userId: String) -> String { "payerClaims.acknowledged.\(userId.lowercased())" }

  private func isAcknowledged(_ id: String, userId: String) -> Bool {
    (defaults.stringArray(forKey: key(userId)) ?? []).contains(id)
  }

  private func acknowledge(_ id: String, userId: String) {
    let known = defaults.stringArray(forKey: key(userId)) ?? []
    guard !known.contains(id) else { return }
    defaults.set(known + [id], forKey: key(userId))
  }
}
