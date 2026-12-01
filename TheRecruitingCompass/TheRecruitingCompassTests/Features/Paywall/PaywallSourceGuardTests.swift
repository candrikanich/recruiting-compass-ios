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

  func test_noWebCheckoutLinkOrMention() {
    let banned = ["http://", "https://", "checkout", "stripe", "trc.app", "recruitingcompass.com", "openURL"]
    for source in Self.sources {
      for word in banned {
        XCTAssertNil(source.code.range(of: word, options: .caseInsensitive), "\(source.name) mentions \(word)")
      }
    }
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

  private static func matchCount(of pattern: String, in text: String) -> Int {
    (try? NSRegularExpression(pattern: pattern))?
      .numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) ?? 0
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

  /// `BillingSession.launchDependencies` builds the one flag store and the session gated on it; BillingSessionTests
  /// prove the session reads that store. The app must take both from one call and never replace either, or billing
  /// would gate on a store that nothing refreshes.
  func test_appTakesItsFlagStoreAndBillingFromOneLaunchCall() {
    let app = Self.compactSource(atRoot: "TheRecruitingCompassApp.swift")
    XCTAssertEqual(Self.matchCount(of: "launchDependencies\\(", in: app), 1, "one launch call, one store, one gate")
    XCTAssertEqual(Self.matchCount(of: "(let|var)launch=", in: app), 1, "no inner scope may shadow `launch`")
    XCTAssertTrue(app.contains("letlaunch=BillingSession.launchDependencies("), "`launch` must be the launch call")
    for (property, value) in [("featureFlagStore", "launch.flags"), ("billingSession", "launch.billing")] {
      let assignment = "(?<![A-Za-z0-9_])[$_]?\(property)(\\.wrappedValue)?=(?!=)"
      XCTAssertEqual(Self.matchCount(of: assignment, in: app), 1, "\(property) must be assigned exactly once")
      XCTAssertTrue(app.contains("_\(property)=State(initialValue:\(value))"), "\(property) must be \(value)")
    }
  }

  /// The cold-launch refresh is what gives the store billing reads this launch's answer; the foreground refresh
  /// does not run on a cold launch.
  func test_appRefreshesItsFlagStoreOnLaunch() {
    let app = Self.compactSource(atRoot: "TheRecruitingCompassApp.swift")
    var remaining = app[...]
    var refreshesOnLaunch = false
    while let task = remaining.range(of: ".task{") {
      let body = Self.firstBracedBlock(in: remaining[task.lowerBound...]) ?? ""
      refreshesOnLaunch = refreshesOnLaunch || body.contains("featureFlagStore.refresh()")
      remaining = remaining[task.upperBound...]
    }
    XCTAssertTrue(refreshesOnLaunch, "a launch .task must refresh the app's flag store")
  }

  /// An alias would let a second store or session be built under a name no guard reads. Whitespace is stripped, so
  /// the alias runs into the next token: no trailing word boundary.
  func test_noProductionAliasForTheFlagStoreOrBillingSession() {
    let alias = "typealias\\w+=(\\w+\\.)?(FeatureFlagStore|BillingSession)"
    let aliased = Self.compactProductionSources
      .filter { $0.code.range(of: alias, options: .regularExpression) != nil }
      .map(\.name)
    XCTAssertEqual(aliased, [], "no typealias may stand in for FeatureFlagStore or BillingSession")
  }

  /// The closure initializer exists for tests; production code building a session with it would skip the tested gate.
  func test_onlyBillingSessionItselfUsesTheClosureGate() {
    let users = Self.compactProductionSources.filter { $0.code.contains("isPaywallEnabled:") }.map(\.name)
    XCTAssertEqual(users, ["BillingSession.swift"], "only BillingSession may build the closure gate")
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
}
