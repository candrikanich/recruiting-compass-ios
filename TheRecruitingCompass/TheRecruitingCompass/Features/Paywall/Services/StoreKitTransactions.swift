import Foundation
import StoreKit

/// The device's own verified StoreKit transactions. The claim's transaction id comes from here and nowhere else:
/// RevenueCat `CustomerInfo` also lists purchases anyone made under this user's app user id, so an id read from it
/// would vouch for a purchase this payer never made (web#1936).
protocol StoreKitTransactionSource: Sendable {
  /// `originalID` of the newest verified transaction for the product, or nil when StoreKit has none.
  func originalTransactionId(forProductId productId: String) async -> String?
  /// `originalID` of every verified, currently entitled transaction on this device.
  func currentEntitlementOriginalIds() async -> [String]
}

struct LiveStoreKitTransactions: StoreKitTransactionSource {
  /// The payload only when StoreKit verified its signature. Generic so a test can feed it `.unverified`, which
  /// StoreKit's own test session never produces.
  static func verifiedPayload<Payload>(_ result: VerificationResult<Payload>?) -> Payload? {
    guard case .verified(let payload)? = result else { return nil }
    return payload
  }

  /// The App Store environment of this install's signed app transaction, or nil when StoreKit throws or the
  /// signature does not verify. `TestFlightGate` reads it here so that no other file touches a `VerificationResult`.
  static func appStoreEnvironment() async -> AppStore.Environment? {
    verifiedPayload(try? await AppTransaction.shared)?.environment
  }

  func originalTransactionId(forProductId productId: String) async -> String? {
    Self.verifiedPayload(await Transaction.latest(for: productId)).map { String($0.originalID) }
  }

  func currentEntitlementOriginalIds() async -> [String] {
    var ids: [String] = []
    for await result in Transaction.currentEntitlements {
      if let transaction = Self.verifiedPayload(result) { ids.append(String(transaction.originalID)) }
    }
    return ids
  }
}
