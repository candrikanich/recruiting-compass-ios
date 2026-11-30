import XCTest
@testable import TheRecruitingCompass

/// Guards the bundled privacy manifest against drifting from the App Store Connect label.
final class PrivacyManifestTests: XCTestCase {
  private typealias Entry = [String: Any]

  private func manifest() throws -> [String: Any] {
    let bundle = Bundle(for: AppDelegate.self)
    let url = try XCTUnwrap(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
    let data = try Data(contentsOf: url)
    return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
  }

  private func collectedTypes() throws -> [Entry] {
    try XCTUnwrap(manifest()["NSPrivacyCollectedDataTypes"] as? [Entry])
  }

  func test_emailAddress_declaresAppFunctionalityAndDeveloperAdvertisingOnly() throws {
    let email = try XCTUnwrap(
      collectedTypes().first {
        $0["NSPrivacyCollectedDataType"] as? String == "NSPrivacyCollectedDataTypeEmailAddress"
      })
    let purposes = Set(try XCTUnwrap(email["NSPrivacyCollectedDataTypePurposes"] as? [String]))
    XCTAssertEqual(purposes, [
      "NSPrivacyCollectedDataTypePurposeAppFunctionality",
      "NSPrivacyCollectedDataTypePurposeDeveloperAdvertising"
    ])
  }

  func test_noEntryIsUsedForTracking() throws {
    XCTAssertEqual(try manifest()["NSPrivacyTracking"] as? Bool, false)
    for entry in try collectedTypes() {
      XCTAssertEqual(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool, false, "\(entry)")
    }
  }

  private func declaration(_ type: String) throws -> Entry? {
    try collectedTypes().first { $0["NSPrivacyCollectedDataType"] as? String == type }
  }

  /// The SDK's bundled manifest says "not linked", but `BillingSession` logs customers in with the Supabase user id.
  private var linksRevenueCat: Bool {
    let project = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("TheRecruitingCompass.xcodeproj/project.pbxproj")
    return ((try? String(contentsOf: project, encoding: .utf8)) ?? "").contains("purchases-ios-spm")
  }

  private func assertLinkedForAppFunctionalityOnly(_ type: String) throws {
    let entry = try XCTUnwrap(declaration(type), "\(type) is not declared")
    XCTAssertEqual(entry["NSPrivacyCollectedDataTypeLinked"] as? Bool, true, "\(type) must be linked")
    XCTAssertEqual(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool, false, "\(type) must not track")
    XCTAssertEqual(
      entry["NSPrivacyCollectedDataTypePurposes"] as? [String],
      ["NSPrivacyCollectedDataTypePurposeAppFunctionality"],
      "\(type) purpose must be App Functionality only"
    )
  }

  func test_projectLinksRevenueCat() {
    XCTAssertTrue(linksRevenueCat, "the RevenueCat guards below are vacuous if the package reference moved")
  }

  func test_revenueCatLinked_declaresPurchaseHistoryAsLinked() throws {
    try XCTSkipUnless(linksRevenueCat)
    try assertLinkedForAppFunctionalityOnly("NSPrivacyCollectedDataTypePurchaseHistory")
  }

  /// RevenueCat 5.102.3 sends the vendor id in the `X-Apple-Device-Identifier` header of every request, with or
  /// without `collectDeviceIdentifiers()`.
  func test_revenueCatLinked_declaresDeviceIDAsLinked() throws {
    try XCTSkipUnless(linksRevenueCat)
    try assertLinkedForAppFunctionalityOnly("NSPrivacyCollectedDataTypeDeviceID")
  }

  func test_manifestDeclaresNoTrackingDomains() throws {
    XCTAssertEqual((try manifest()["NSPrivacyTrackingDomains"] as? [Any])?.count, 0)
  }

  /// Device identifiers are never handed to RevenueCat, and no advertising or tracking framework is imported.
  func test_appNeverCollectsDeviceIdentifiersOrImportsTrackingFrameworks() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("TheRecruitingCompass")
    let walker = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
    var scanned = 0
    for case let url as URL in walker where url.pathExtension == "swift" {
      let text = try String(contentsOf: url, encoding: .utf8)
      let code = text.replacingOccurrences(of: "(?<!:)//.*", with: "", options: .regularExpression)
      scanned += 1
      for banned in ["collectDeviceIdentifiers", "import AdSupport", "import AppTrackingTransparency"] {
        XCTAssertFalse(code.contains(banned), "\(url.lastPathComponent) uses \(banned)")
      }
    }
    XCTAssertGreaterThan(scanned, 50, "the source walk found too few files")
  }
}
