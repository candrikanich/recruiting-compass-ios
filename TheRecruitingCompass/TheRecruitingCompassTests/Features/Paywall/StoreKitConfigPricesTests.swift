import XCTest

/// The local StoreKit config backs UI tests, so its prices must equal the live App Store Connect US prices
/// (read 2026-12-15, ios#811): 2 players yearly is 147.99, not the rounded 148.00.
final class StoreKitConfigPricesTests: XCTestCase {
  private func displayPrice(of productID: String) throws -> String {
    let config = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("Config/TRCSubscriptions.storekit")
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: config)) as? [String: Any])
    let groups = try XCTUnwrap(json["subscriptionGroups"] as? [[String: Any]])
    let subscriptions = groups.flatMap { $0["subscriptions"] as? [[String: Any]] ?? [] }
    let match = try XCTUnwrap(subscriptions.first { $0["productID"] as? String == productID }, productID)
    return try XCTUnwrap(match["displayPrice"] as? String)
  }

  func testTwoPlayerAnnualPriceMatchesAppStoreConnect() throws {
    XCTAssertEqual(try displayPrice(of: "trc_players_2_annual"), "147.99")
  }

  func testOnePlayerAndTwoPlayerMonthlyPricesMatchTheTerms() throws {
    XCTAssertEqual(try displayPrice(of: "trc_players_1_annual"), "99.00")
    XCTAssertEqual(try displayPrice(of: "trc_players_1_monthly"), "12.99")
    XCTAssertEqual(try displayPrice(of: "trc_players_2_monthly"), "19.49")
  }
}
