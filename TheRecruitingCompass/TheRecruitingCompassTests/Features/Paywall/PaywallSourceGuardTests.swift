import XCTest

/// Paywall rules a reviewer should not have to re-read for: no price in the app, no way out to web checkout, and no
/// pressure language (the audience includes minors).
final class PaywallSourceGuardTests: XCTestCase {
  private static let sourceRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("TheRecruitingCompass")

  private static var sources: [(name: String, code: String)] {
    let features = sourceRoot.appendingPathComponent("Features")
    let paywall = features.appendingPathComponent("Paywall")
    let plan = features.appendingPathComponent("Entitlement/Views/PlanView.swift")
    var urls = [plan]
    if let walker = FileManager.default.enumerator(at: paywall, includingPropertiesForKeys: nil) {
      urls += walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }
    return urls.compactMap { url in
      guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
      return (url.lastPathComponent, strippingComments(from: text))
    }
  }

  private static func strippingComments(from source: String) -> String {
    source
      .replacingOccurrences(of: "/\\*[\\s\\S]*?\\*/", with: "", options: .regularExpression)
      .replacingOccurrences(of: "(?<!:)//.*", with: "", options: .regularExpression)
  }

  func test_sourcesWereFound() {
    let names = Self.sources.map(\.name)
    XCTAssertTrue(names.contains("PaywallView.swift"), "\(names)")
    XCTAssertTrue(names.contains("PaywallViewModel.swift"), "\(names)")
    XCTAssertTrue(names.contains("PlanView.swift"), "\(names)")
  }

  /// Currency symbol then digits, or a decimal amount. A lone `$0` / `$1` closure argument is not a price.
  private let priceLiteral = "\\$\\s?\\d{2,}|\\$\\s?\\d[.,]\\d|[€£]\\s?\\d|\\d+[.,]\\d{2}\\b"

  func test_noHardCodedPrice() {
    for source in Self.sources {
      XCTAssertNil(
        source.code.range(of: priceLiteral, options: .regularExpression),
        "\(source.name) contains a price literal; prices come from the store"
      )
    }
  }

  private static let bannedWebWords = [
    "http://", "https://", "checkout", "stripe", "trc.app", "recruitingcompass.com", "openURL"
  ]

  /// The one address the Plan footer may show (ios#811, web `plan.vue`): an email is not a way to buy on the web.
  /// Only this exact literal is removed before scanning, so a bare domain or a URL still fails.
  private static let allowedSupportEmail = "support@therecruitingcompass.com"

  static func webMentions(in code: String) -> [String] {
    let scanned = code.replacingOccurrences(of: allowedSupportEmail, with: "")
    return bannedWebWords.filter { scanned.range(of: $0, options: .caseInsensitive) != nil }
  }

  func test_noWebCheckoutLinkOrMention() {
    for source in Self.sources {
      XCTAssertEqual(Self.webMentions(in: source.code), [], "\(source.name) mentions a web purchase path")
    }
  }

  func test_guardAllowsOnlyTheExactSupportEmail() {
    XCTAssertEqual(Self.webMentions(in: "\"email support@therecruitingcompass.com.\""), [])
    XCTAssertEqual(Self.webMentions(in: "\"therecruitingcompass.com\""), ["recruitingcompass.com"])
    XCTAssertEqual(Self.webMentions(in: "\"visit www.myrecruitingcompass.com\""), ["recruitingcompass.com"])
    XCTAssertEqual(
      Self.webMentions(in: "\"https://myrecruitingcompass.com/pricing\""), ["https://", "recruitingcompass.com"])
    XCTAssertEqual(Self.webMentions(in: "\"sales@therecruitingcompass.com\""), ["recruitingcompass.com"])
    XCTAssertEqual(
      Self.webMentions(in: "\"support@therecruitingcompass.com\" + \"https://x.example/checkout\""),
      ["https://", "checkout"])
  }

  func test_noPressureLanguage() {
    let banned = [
      "hurry", "limited time", "last chance", "don't miss", "act now", "expires", "only today", "running out",
      "before it's too late", "you'll lose", "don't wait", "special offer", "% off"
    ]
    for source in Self.sources {
      for phrase in banned {
        XCTAssertNil(source.code.range(of: phrase, options: .caseInsensitive), "\(source.name) says \(phrase)")
      }
    }
  }

  private static func source(_ relativePath: String) -> String {
    let url = sourceRoot.appendingPathComponent("Features").appendingPathComponent(relativePath)
    return (try? String(contentsOf: url, encoding: .utf8)).map(strippingComments(from:)) ?? ""
  }

  /// Comment-free source with every whitespace character removed, so a reformat cannot hide or fake a match.
  private static func compactSource(atRoot fileName: String) -> String {
    let url = sourceRoot.appendingPathComponent(fileName)
    let code = (try? String(contentsOf: url, encoding: .utf8)).map(strippingComments(from:)) ?? ""
    return code.filter { !$0.isWhitespace }
  }

  /// Every production Swift file, comment-free with whitespace removed.
  private static var compactProductionSources: [(name: String, code: String)] {
    guard let walker = FileManager.default.enumerator(at: sourceRoot, includingPropertiesForKeys: nil) else {
      return []
    }
    return walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.compactMap { url in
      guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
      return (url.lastPathComponent, strippingComments(from: text).filter { !$0.isWhitespace })
    }
  }

  /// The write-gate alert must read the role-aware text, not the parent-only constant.
  func test_writeGateNoticeIsRoleAware() {
    let modifier = Self.source("Entitlement/Views/WriteGatedModifier.swift")
    XCTAssertTrue(modifier.contains("gate.noticeMessage"), "the notice must come from the gate's role-aware text")
    XCTAssertFalse(modifier.contains("WriteGate.subscriptionMessage"), "the parent-only text must not be hard-wired")
  }

  /// The write gate must be told the signed-in user's role; a fixed role would tell every athlete to renew.
  func test_writeGateGetsTheSignedInRole() {
    let modifier = Self.source("Entitlement/Views/WriteGatedModifier.swift").filter { !$0.isWhitespace }
    guard let attach = modifier.range(of: "gate.attach("),
      let arguments = Self.firstBracedBlock(in: modifier[attach.lowerBound...], open: "(", close: ")")
    else { return XCTFail("the write gate is never attached") }
    let readsSignedInRole = "role:\\{(\\[authManager\\]in)?authManager\\.user\\?\\.role\\}$"
    XCTAssertNotNil(
      arguments.range(of: readsSignedInRole, options: .regularExpression),
      "the write gate must read the signed-in role, got \(arguments)"
    )
  }

  /// Only a parent may become a RevenueCat customer, so the app must hand billing the signed-in role and re-sync
  /// when that role loads, not just when the user id changes.
  func test_appBillingSessionReadsTheSignedInRoleAndResyncsOnIt() {
    let app = Self.compactSource(atRoot: "TheRecruitingCompassApp.swift")
    if let start = app.range(of: "BillingSession.launchDependencies("),
      let arguments = Self.firstBracedBlock(in: app[start.lowerBound...], open: "(", close: ")") {
      XCTAssertNotNil(
        arguments.range(of: "^role:\\{AuthManager\\.shared\\.user\\?\\.role\\},?$", options: .regularExpression),
        "billing must read the signed-in role, with the shipped store and SDK, got \(arguments)"
      )
    } else {
      XCTFail("the app never creates a BillingSession")
    }

    guard let sync = app.range(of: "billingSession.sync("),
      let task = app[..<sync.lowerBound].range(of: ".task(id:", options: .backwards),
      let key = Self.firstBracedBlock(in: app[task.lowerBound...], open: "(", close: ")")
    else { return XCTFail("billing is not synced from a .task(id:)") }
    XCTAssertTrue(key.contains("userId:authManager.user?.id"), "billing must re-sync when the account changes")
    XCTAssertTrue(key.contains("role:authManager.user?.role"), "billing must re-sync when the role loads, got \(key)")
  }

  /// Starting the SDK contacts RevenueCat. Only the adapter may do it, once, already identified as the user, so no
  /// anonymous customer exists; a second call site (say, back in `App.init`) would send every install's IP.
  func test_onlyTheAdapterStartsTheSDK_andOnlyAsAnIdentifiedUser() {
    let callers = Self.compactProductionSources
      .filter { $0.code.contains("Purchases.configure(") || $0.code.contains("Configuration.Builder(") }
      .map(\.name)
    XCTAssertEqual(callers, ["RevenueCatPurchases.swift"], "only the adapter may start the SDK")

    let adapter = Self.source("Paywall/Services/RevenueCatPurchases.swift").filter { !$0.isWhitespace }
    XCTAssertEqual(adapter.components(separatedBy: "Purchases.configure(").count - 1, 1)
    XCTAssertTrue(
      adapter.contains("Purchases.configure(withAPIKey:apiKey,appUserID:appUserId)"),
      "the SDK must start identified as the signed-in user, never anonymous"
    )
  }

  /// The closure initializer exists for tests; production code building a session with it would skip the tested gate.
  func test_onlyBillingSessionItselfUsesTheClosureGate() {
    let users = Self.compactProductionSources.filter { $0.code.contains("isPaywallEnabled:") }.map(\.name)
    XCTAssertEqual(users, ["BillingSession.swift"], "only BillingSession may build the closure gate")
  }

  /// The live StoreKit adapter file, exactly, from its first import. Pinned whole because a `VerificationResult`
  /// payload can be read in many shapes (`switch`, `if case .unverified`, `payloadValue`, a non-generic overload of
  /// the helper in an extension, which Swift prefers) and a ban list misses the next one. `verifiedPayload`'s own test
  /// cannot see a read that skips it, and an unverified transaction id would vouch for a purchase StoreKit never
  /// signed (web#1936). Changing the file means changing this text on purpose.
  private static let pinnedLiveStoreKitAdapter = """
    import Foundation
    import StoreKit

    protocol StoreKitTransactionSource: Sendable {
      func originalTransactionId(forProductId productId: String) async -> String?
      func currentEntitlementOriginalIds() async -> [String]
    }

    struct LiveStoreKitTransactions: StoreKitTransactionSource {
      static func verifiedPayload<Payload>(_ result: VerificationResult<Payload>?) -> Payload? {
        guard case .verified(let payload)? = result else { return nil }
        return payload
      }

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
    """

  func test_liveStoreKitAdapterIsExactlyTheVerifiedFilteredReads() {
    let url = Self.sourceRoot.appendingPathComponent("Features/Paywall/Services/StoreKitTransactions.swift")
    let code = Self.codeTokens((try? String(contentsOf: url, encoding: .utf8)) ?? "")
    XCTAssertFalse(code.isEmpty, "StoreKitTransactions.swift was not found")
    XCTAssertEqual(
      code, Self.codeTokens(Self.pinnedLiveStoreKitAdapter),
      "every StoreKit read must be the pinned verifiedPayload call; anything added in this file can read unverified"
    )
  }

  /// A second reader elsewhere bypasses the pinned file, whichever StoreKit sequence it reads (`unfinished`, `all`,
  /// `updates`, `currentEntitlement(for:)`), so the shapes are banned, not the API names. `Transaction.` needs a word
  /// boundary so RevenueCat's `StoreTransaction` or StoreKit 1's `SKPaymentTransaction` stay legal. Outside the
  /// adapter no file names StoreKit's `Transaction` today: `RevenueCatPurchases.swift` imports StoreKit but reads none.
  func test_onlyTheLiveAdapterTouchesStoreKitVerificationResults() {
    let shapes = [
      "\\.unverified", "\\.verified\\(", "VerificationResult", "(?i:payloadValue)", "verifiedPayload",
      "StoreKit\\.Transaction", "\\bTransaction\\."
    ]
    guard let walker = FileManager.default.enumerator(at: Self.sourceRoot, includingPropertiesForKeys: nil) else {
      return XCTFail("production sources were not found")
    }
    let readers = walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.compactMap { url in
      let code = Self.codeTokens((try? String(contentsOf: url, encoding: .utf8)) ?? "")
      return shapes.contains { code.range(of: $0, options: .regularExpression) != nil } ? url.lastPathComponent : nil
    }
    XCTAssertEqual(readers, ["StoreKitTransactions.swift"], "only the pinned adapter may read StoreKit results")
  }

  /// Code with comments removed, string literals emptied to `""` and whitespace removed, so neither prose nor a
  /// quoted copy of the required call can fake or hide a match.
  private static func codeTokens(_ source: String) -> String {
    var code = ""
    var rest = Substring(source)
    while let char = rest.first {
      if rest.hasPrefix("//") {
        rest = rest.drop { $0 != "\n" }
      } else if rest.hasPrefix("/*") {
        rest = rest.range(of: "*/").map { rest[$0.upperBound...] } ?? ""
      } else if rest.hasPrefix("\"\"\"") {
        let body = rest.dropFirst(3)
        rest = body.range(of: "\"\"\"").map { body[$0.upperBound...] } ?? ""
        code += "\"\""
      } else if char == "\"" {
        rest = rest.dropFirst()
        while let next = rest.first, next != "\"", next != "\n" {
          rest = rest.dropFirst(next == "\\" ? 2 : 1)
        }
        rest = rest.dropFirst()
        code += "\"\""
      } else {
        code.append(char)
        rest = rest.dropFirst()
      }
    }
    return code.filter { !$0.isWhitespace }
  }

  /// The text between the first `open` and its matching `close` in `text`, or nil when they do not balance.
  private static func firstBracedBlock(
    in text: Substring, open: Character = "{", close: Character = "}"
  ) -> Substring? {
    guard let start = text.firstIndex(of: open) else { return nil }
    var depth = 0
    var index = start
    while index < text.endIndex {
      if text[index] == open { depth += 1 }
      if text[index] == close { depth -= 1 }
      if depth == 0 { return text[text.index(after: start)..<index] }
      index = text.index(after: index)
    }
    return nil
  }

  /// A frame or content shape outside a borderless `Button` can grow its layout box without growing the tap area,
  /// so Terms, Privacy and Restore keep both inside the label closure.
  func test_legalAndRestoreTapAreasLiveInsideTheButtonLabel() {
    let view = Self.source("Paywall/Views/PaywallView.swift")
    for marker in ["func legalButton", "Task { await model.restore() }"] {
      guard let start = view.range(of: marker)?.lowerBound,
        let label = view[start...].range(of: "label:"),
        let labelBody = Self.firstBracedBlock(in: view[label.upperBound...])
      else {
        XCTFail("\(marker) is not a label-style Button")
        continue
      }
      XCTAssertTrue(labelBody.contains(".frame(minHeight: 44)"), "\(marker): 44pt frame outside the label")
      XCTAssertTrue(labelBody.contains(".contentShape(Rectangle())"), "\(marker): contentShape outside the label")
    }
  }

  /// The tap target is the Button's label: a frame applied outside the Button only grows the layout, not the hit area.
  func test_claimRetryButtonHasA44ptHitAreaOnItsLabel() throws {
    let view = try XCTUnwrap(Self.sources.first { $0.name == "PaywallView.swift" }).code
    let label = try XCTUnwrap(
      view.range(of: "Button\\(action: retryClaim\\) \\{[\\s\\S]*?\\n      \\}", options: .regularExpression)
    )
    let block = String(view[label])
    XCTAssertTrue(block.contains(".frame(minHeight: 44)"), block)
    XCTAssertTrue(block.contains(".contentShape(Rectangle())"), block)
  }
}
