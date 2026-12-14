import XCTest
@testable import TheRecruitingCompass

/// Mirrors web `tests/unit/pages/legal/termsCopy.spec.ts` at Terms revision 2026-12-14 (web#2068, web#2072, web#2209),
/// with the App Review 3.1.1 deviation decided in ios#770: §22 is Apple-only, so it omits web's price sentence, its
/// website paragraph, and the website halves of (f) and (h). The in-app Terms never quote a price or point to a
/// purchase outside in-app purchase. For the same reason §22(c) omits web's "email support to work out a plan for
/// three or more players" sentence (web#2209).
final class TermsOfServiceContentTests: XCTestCase {
  private var subscriptionText: String {
    ([TermsOfServiceContent.subscriptionsHeading] + TermsOfServiceContent.subscriptionClauses).joined(separator: " ")
  }

  // MARK: - Section 22, web Terms 2026-12-14 minus the website and price wording (ios#770)

  private static let expectedSection22A =
    "(a) Founding Families. A family account created on or before January 31, 2027 (Eastern Time) is a \"Founding " +
    "Family.\" A Founding Family keeps full access at no charge for as long as the family account stays active and " +
    "we offer the Service. A family account that is deleted and created again after January 31, 2027 is not a " +
    "Founding Family."

  private static let expectedSection22B =
    "(b) Who can subscribe. Only a parent or guardian who is 18 or older can buy a subscription. Athletes cannot " +
    "buy one."

  private static let expectedSection22C =
    "(c) Plans and prices. A subscription is priced by the number of players it covers, and each added player costs " +
    "less than the first. Plans cover one or two players. If one of your players is already covered as a " +
    "Founding Family, you pay only the added-player price for the others. The plan, price, and billing period are " +
    "shown before you confirm, and that is the price you pay."

  private static let expectedSection22D =
    "(d) Automatic renewal. A subscription renews automatically at the end of each billing period, at the price " +
    "then in effect, until you cancel it."

  private static let expectedSection22E =
    "(e) Billing and cancellation. Subscriptions bought in the Apple App Store are billed and managed by Apple. " +
    "Payment is charged to your Apple ID when you confirm the purchase, and you cancel through your Apple ID " +
    "subscription settings. For an App Store subscription, cancellation takes effect at the end of the current " +
    "billing period. To avoid being charged for the next period, cancel at least 24 hours before the current " +
    "period ends."

  private static let expectedSection22F =
    "(f) Refunds. Refunds for App Store purchases are governed by Apple's policies, and you request them from " +
    "Apple. We do not give prorated refunds for a partial billing period unless the law requires one. Cancelling " +
    "stops your next renewal; it does not refund a period you have already paid for."

  private static let expectedSection22G =
    "(g) Free trials and read-only access. A family account created after January 31, 2027 starts with a free " +
    "trial of at least 30 days. A trial needs no payment details and does not turn into a paid subscription by " +
    "itself. When a trial or subscription ends, your family account becomes read-only: you can view and export " +
    "your data but cannot add or change it, and your public athlete profile is not available until a subscription " +
    "is active."

  private static let expectedSection22H =
    "(h) Price changes. We will give existing subscribers at least 30 days' notice before a price change takes " +
    "effect. Apple may also ask you to agree to a price increase before it applies to an App Store subscription."

  private static let expectedSection22I =
    "(i) Your data. We do not delete your data when a subscription lapses. Section 14 continues to apply."

  /// The paragraphs `TermsOfServiceView` renders for §22, one `LegalBodyText` each, in order.
  private static let expectedSection22Paragraphs = [
    expectedSection22A, expectedSection22B, expectedSection22C, expectedSection22D, expectedSection22E,
    expectedSection22F, expectedSection22G, expectedSection22H, expectedSection22I
  ]

  private func clause(_ label: String) throws -> String {
    try XCTUnwrap(
      TermsOfServiceContent.subscriptionClauses.first { $0.hasPrefix("(\(label)) ") }, "no §22(\(label)) paragraph")
  }

  func testSection22HeadingIsUnchanged() {
    XCTAssertEqual(TermsOfServiceContent.subscriptionsHeading, "22. Subscriptions and Payments")
  }

  func testSection22PlansAndPricesMatchExpectedExactly() throws {
    XCTAssertEqual(try clause("c"), Self.expectedSection22C)
  }

  func testSection22BillingAndCancellationMatchesWebExactly() throws {
    XCTAssertEqual(try clause("e"), Self.expectedSection22E)
  }

  func testSection22RefundsMatchExpectedExactly() throws {
    XCTAssertEqual(try clause("f"), Self.expectedSection22F)
  }

  func testSection22PriceChangesMatchExpectedExactly() throws {
    XCTAssertEqual(try clause("h"), Self.expectedSection22H)
  }

  func testSection22UnchangedSubsectionsMatchExpectedExactly() throws {
    XCTAssertEqual(try clause("a"), Self.expectedSection22A)
    XCTAssertEqual(try clause("b"), Self.expectedSection22B)
    XCTAssertEqual(try clause("d"), Self.expectedSection22D)
    XCTAssertEqual(try clause("g"), Self.expectedSection22G)
    XCTAssertEqual(try clause("i"), Self.expectedSection22I)
  }

  /// `TermsOfServiceView` renders each `subscriptionClauses` element as its own `LegalBodyText`, so the nine
  /// clauses are exactly (a) through (i): no unlabeled extra paragraph after (e).
  func testSection22HasExactlyNineClausesInOrder() {
    let clauses = TermsOfServiceContent.subscriptionClauses
    XCTAssertEqual(clauses.count, 9)
    XCTAssertEqual(
      clauses.map { String($0.prefix(4)) }, ["(a) ", "(b) ", "(c) ", "(d) ", "(e) ", "(f) ", "(g) ", "(h) ", "(i) "])
    XCTAssertEqual(clauses, Self.expectedSection22Paragraphs)
  }

  func testSection22ParagraphsMatchExpectedInOrder() {
    XCTAssertEqual(TermsOfServiceContent.subscriptionClauses, Self.expectedSection22Paragraphs)
  }

  // MARK: - Apple-only guard (App Review 3.1.1; mirrors origin/main testBillsSubscriptionsThroughAppleOnly)

  func testBillsSubscriptionsThroughAppleOnly() {
    let banned = ["website", "stripe", "payment processor", "Plan page", "$", "/year", "/month"]
    for phrase in banned {
      XCTAssertFalse(subscriptionText.localizedCaseInsensitiveContains(phrase), "§22 must not contain \(phrase)")
    }
  }

  func testNeverSaysWebsiteCheckoutIsAvailableToday() {
    let phrases = [
      "available now", "now available", "available today", "launched", "today", "is live", "coming soon"
    ]
    for phrase in phrases {
      XCTAssertNil(subscriptionText.range(of: phrase, options: .caseInsensitive), phrase)
    }
  }

  // MARK: - Whole Terms (content + view source): never "TRC"

  private static var termsSourceFiles: [URL] {
    let legal = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("TheRecruitingCompass/Features/Legal")
    return [
      legal.appendingPathComponent("Models/TermsOfServiceContent.swift"),
      legal.appendingPathComponent("Views/TermsOfServiceView.swift")
    ]
  }

  private func wholeTermsSource() throws -> String {
    try Self.termsSourceFiles.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
  }

  func testTermsNeverSayTRC() throws {
    let terms = try wholeTermsSource()
    XCTAssertNil(terms.range(of: #"\bTRC\b"#, options: .regularExpression))
    XCTAssertNil(subscriptionText.range(of: #"\bTRC\b"#, options: .regularExpression))
  }

  // MARK: - Plans and prices (mirrors web termsCopy.spec.ts D4, D5; web#2042)

  func testPricesByPlayerCountMatchingTheTiers() {
    XCTAssertTrue(subscriptionText.contains(
      "A subscription is priced by the number of players it covers, and each added player costs less than the first."))
    XCTAssertTrue(subscriptionText.contains("Plans cover one or two players."))
    XCTAssertFalse(subscriptionText.contains("4 or more players"))
    // 3.1.1: web#2209 tells three-plus-player families to email support; the in-app Terms must not.
    XCTAssertFalse(subscriptionText.localizedCaseInsensitiveContains("support@"))
    XCTAssertFalse(subscriptionText.localizedCaseInsensitiveContains("three or more players"))
    XCTAssertTrue(subscriptionText.contains(
      "If one of your players is already covered as a Founding Family, you pay only the added-player price for the others."))
    XCTAssertTrue(subscriptionText.contains("Only a parent or guardian who is 18 or older can buy a subscription."))
    XCTAssertTrue(subscriptionText.contains(
      "To avoid being charged for the next period, cancel at least 24 hours before the current period ends."))
    XCTAssertTrue(subscriptionText.contains(
      "A trial needs no payment details and does not turn into a paid subscription by itself."))
    XCTAssertFalse(subscriptionText.contains("each sibling's family"))
    let denied = [
      "billed per family", "every member", "whole family",
      "sibling player", "first player", "additional sibling"
    ]
    for old in denied {
      XCTAssertNil(subscriptionText.range(of: old, options: .caseInsensitive), old)
    }
  }

  // MARK: - Section 16 (mirrors web termsCopy.spec.ts "terms of service fit disclaimer")

  private var fitSignalsText: String {
    ([TermsOfServiceContent.fitSignalsHeading] + TermsOfServiceContent.fitSignalsClauses).joined(separator: " ")
  }

  func testFitSignalsHeading() {
    XCTAssertEqual(TermsOfServiceContent.fitSignalsHeading, "16. Fit Signals Disclaimer")
  }

  func testFitSignalsDropAttorneyReviewPlaceholder() {
    XCTAssertNil(fitSignalsText.range(of: "subject to attorney review", options: .caseInsensitive))
  }

  func testFitSignalsNeverMentionFitScore() {
    XCTAssertNil(fitSignalsText.range(of: "fit score", options: .caseInsensitive))
  }

  func testFitSignalsKeepNotAGuaranteeWording() {
    XCTAssertTrue(fitSignalsText.contains(
      "Fit signals are not an official assessment, guarantee of admission, scholarship offer, or endorsement by any "
        + "institution or athletic program."))
    XCTAssertTrue(fitSignalsText.contains("They do not assess athletic ability or roster opportunity."))
  }
}
