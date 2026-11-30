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

  private func assertLinkedNotTracking(_ type: String, purposes: Set<String>) throws {
    let entry = try XCTUnwrap(declaration(type), "\(type) is not declared")
    XCTAssertEqual(entry["NSPrivacyCollectedDataTypeLinked"] as? Bool, true, "\(type) must be linked")
    XCTAssertEqual(entry["NSPrivacyCollectedDataTypeTracking"] as? Bool, false, "\(type) must not track")
    let declared = try XCTUnwrap(entry["NSPrivacyCollectedDataTypePurposes"] as? [String])
    XCTAssertEqual(Set(declared), purposes, "\(type) purposes")
    XCTAssertEqual(declared.count, purposes.count, "\(type) repeats a purpose")
  }

  func test_projectLinksRevenueCat() {
    XCTAssertTrue(linksRevenueCat, "the RevenueCat guards below are vacuous if the package reference moved")
  }

  func test_revenueCatLinked_declaresPurchaseHistoryAsLinked() throws {
    try XCTSkipUnless(linksRevenueCat)
    try assertLinkedNotTracking("NSPrivacyCollectedDataTypePurchaseHistory", purposes: [
      "NSPrivacyCollectedDataTypePurposeAppFunctionality",
      "NSPrivacyCollectedDataTypePurposeAnalytics"
    ])
  }

  /// RevenueCat 5.102.3 sends the vendor id in the `X-Apple-Device-Identifier` header of every request, with or
  /// without `collectDeviceIdentifiers()`.
  func test_revenueCatLinked_declaresDeviceIDAsLinked() throws {
    try XCTSkipUnless(linksRevenueCat)
    try assertLinkedNotTracking("NSPrivacyCollectedDataTypeDeviceID", purposes: [
      "NSPrivacyCollectedDataTypePurposeAppFunctionality"
    ])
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
    let trackingImport = "\\bimport\\s+(\\w+\\s+)?(AdSupport|AppTrackingTransparency)\\b"
    var scanned = 0
    for case let url as URL in walker where url.pathExtension == "swift" {
      let text = try String(contentsOf: url, encoding: .utf8)
      let code = text.replacingOccurrences(of: "(?<!:)//.*", with: "", options: .regularExpression)
      scanned += 1
      XCTAssertFalse(code.contains("collectDeviceIdentifiers"), "\(url.lastPathComponent) collects device ids")
      XCTAssertNil(
        code.range(of: trackingImport, options: .regularExpression),
        "\(url.lastPathComponent) imports a tracking framework"
      )
    }
    XCTAssertGreaterThan(scanned, 50, "the source walk found too few files")
  }

  /// No Info.plist may ask for tracking permission.
  func test_noInfoPlistAsksForTrackingPermission() throws {
    let config = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Config")
    let plists = try FileManager.default.contentsOfDirectory(at: config, includingPropertiesForKeys: nil)
      .filter { $0.lastPathComponent.hasPrefix("Info") && $0.pathExtension == "plist" }
    XCTAssertGreaterThanOrEqual(plists.count, 2, "expected Info.plist and Info-Release.plist")
    for url in plists {
      let text = try String(contentsOf: url, encoding: .utf8)
      XCTAssertFalse(text.contains("NSUserTrackingUsageDescription"), "\(url.lastPathComponent) asks for ATT")
    }
  }
}
