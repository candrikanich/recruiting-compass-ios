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
  func originalTransactionId(forProductId productId: String) async -> String? {
    guard case .verified(let transaction)? = await Transaction.latest(for: productId) else { return nil }
    return String(transaction.originalID)
  }

  func currentEntitlementOriginalIds() async -> [String] {
    var ids: [String] = []
    for await result in Transaction.currentEntitlements {
      if case .verified(let transaction) = result { ids.append(String(transaction.originalID)) }
    }
    return ids
  }
}
