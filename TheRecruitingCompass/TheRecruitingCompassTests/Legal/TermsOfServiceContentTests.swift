import XCTest
@testable import TheRecruitingCompass

/// Mirrors web `tests/unit/pages/legal/termsSubscriptions.spec.ts` and `termsCopy.spec.ts` at Terms revision
/// 2026-12-08 (web#2068, web#2072): §22 must match the web Terms word for word, and website-billing wording is
/// allowed only as the four approved conditional sentences (ios#770).
final class TermsOfServiceContentTests: XCTestCase {
  private var subscriptionText: String {
    ([TermsOfServiceContent.subscriptionsHeading] + TermsOfServiceContent.subscriptionClauses).joined(separator: " ")
  }

  // MARK: - Section 22, word for word with web Terms 2026-12-08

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
    "less than the first. As a guide, one player costs $99/year or $12.99/month, and each added player adds " +
    "$49/year or $6.50/month, rounded to the nearest App Store price. The top plan covers 4 or more players. If one " +
    "of your players is already covered as a Founding Family, you pay only the added-player price for the others. " +
    "The plan, price, and billing period are shown before you confirm, and that is the price you pay."

  private static let expectedSection22D =
    "(d) Automatic renewal. A subscription renews automatically at the end of each billing period, at the price " +
    "then in effect, until you cancel it."

  private static let expectedSection22E =
    "(e) Billing and cancellation. Subscriptions bought in the Apple App Store are billed and managed by Apple. " +
    "Payment is charged to your Apple ID when you confirm the purchase, and you cancel through your Apple ID " +
    "subscription settings. For an App Store subscription, cancellation takes effect at the end of the current " +
    "billing period. To avoid being charged for the next period, cancel at least 24 hours before the current " +
    "period ends."

  private static let expectedSection22EWebsite =
    "If you subscribe on our website, the purchase is processed by our payment processor, Stripe, and you are " +
    "charged when you confirm the purchase. You can cancel a website subscription at any time from the Plan page " +
    "of your account."

  private static let expectedSection22F =
    "(f) Refunds. Refunds for App Store purchases are governed by Apple's policies, and you request them from " +
    "Apple. We handle refunds for purchases made on our website. We do not give prorated refunds for a partial " +
    "billing period unless the law requires one. Cancelling stops your next renewal; it does not refund a period " +
    "you have already paid for."

  private static let expectedSection22G =
    "(g) Free trials and read-only access. A family account created after January 31, 2027 starts with a free " +
    "trial of at least 30 days. A trial needs no payment details and does not turn into a paid subscription by " +
    "itself. When a trial or subscription ends, your family account becomes read-only: you can view and export " +
    "your data but cannot add or change it, and your public athlete profile is not available until a subscription " +
    "is active."

  private static let expectedSection22H =
    "(h) Price changes. Whether you subscribe through our website or the App Store, we will give existing " +
    "subscribers at least 30 days' notice before a price change takes effect. Apple may also ask you to agree to a " +
    "price increase before it applies to an App Store subscription."

  private static let expectedSection22I =
    "(i) Your data. We do not delete your data when a subscription lapses. Section 14 continues to apply."

  /// The paragraphs `TermsOfServiceView` renders for §22, one `LegalBodyText` each, in order.
  private static let expectedSection22Paragraphs = [
    expectedSection22A, expectedSection22B, expectedSection22C, expectedSection22D, expectedSection22E,
    expectedSection22EWebsite, expectedSection22F, expectedSection22G, expectedSection22H, expectedSection22I
  ]

  private func clause(_ label: String) throws -> String {
    try XCTUnwrap(
      TermsOfServiceContent.subscriptionClauses.first { $0.hasPrefix("(\(label)) ") }, "no §22(\(label)) paragraph")
  }

  func testSection22HeadingIsUnchanged() {
    XCTAssertEqual(TermsOfServiceContent.subscriptionsHeading, "22. Subscriptions and Payments")
  }

  func testSection22PlansAndPricesMatchWebExactly() throws {
    XCTAssertEqual(try clause("c"), Self.expectedSection22C)
  }

  func testSection22BillingAndCancellationMatchesWebExactly() throws {
    XCTAssertEqual(try clause("e"), Self.expectedSection22E)
  }

  func testSection22RefundsMatchWebExactly() throws {
    XCTAssertEqual(try clause("f"), Self.expectedSection22F)
  }

  func testSection22PriceChangesMatchWebExactly() throws {
    XCTAssertEqual(try clause("h"), Self.expectedSection22H)
  }

  func testSection22UnchangedSubsectionsMatchWebExactly() throws {
    XCTAssertEqual(try clause("a"), Self.expectedSection22A)
    XCTAssertEqual(try clause("b"), Self.expectedSection22B)
    XCTAssertEqual(try clause("d"), Self.expectedSection22D)
    XCTAssertEqual(try clause("g"), Self.expectedSection22G)
    XCTAssertEqual(try clause("i"), Self.expectedSection22I)
  }

  /// `TermsOfServiceView` renders each `subscriptionClauses` element as its own `LegalBodyText`, so the website
  /// paragraph must be a separate element between (e) and (f): not merged into (e), not dropped.
  func testWebsiteParagraphRendersAsItsOwnParagraphBetweenEAndF() {
    let clauses = TermsOfServiceContent.subscriptionClauses
    guard let eIndex = clauses.firstIndex(where: { $0.hasPrefix("(e) ") }) else {
      return XCTFail("no §22(e) paragraph")
    }
    XCTAssertLessThan(eIndex + 2, clauses.count, "§22 ends before the website paragraph and (f)")
    guard eIndex + 2 < clauses.count else { return }
    XCTAssertEqual(clauses[eIndex + 1], Self.expectedSection22EWebsite)
    XCTAssertTrue(clauses[eIndex + 2].hasPrefix("(f) "), clauses[eIndex + 2])
  }

  func testSection22ParagraphsMatchWebInOrder() {
    XCTAssertEqual(TermsOfServiceContent.subscriptionClauses, Self.expectedSection22Paragraphs)
  }

  // MARK: - Website-billing allow-list (replaces the Apple-only guard; mirrors web termsSubscriptions.spec.ts)

  private static let approvedWebsiteSentences: Set<String> = [
    "If you subscribe on our website, the purchase is processed by our payment processor, Stripe, and you are "
      + "charged when you confirm the purchase.",
    "You can cancel a website subscription at any time from the Plan page of your account.",
    "We handle refunds for purchases made on our website.",
    "Whether you subscribe through our website or the App Store, we will give existing subscribers at least 30 "
      + "days' notice before a price change takes effect."
  ]

  private static let websiteBillingPattern =
    #"website|stripe|processor|processed|\bcards?\b|plan page|helcim|paypal|paddle|braintree|square"#

  private func sentences(_ text: String) -> [String] {
    text.replacingOccurrences(of: #"(?<=[.!?;])\s+(?=[A-Z(])"#, with: "\n", options: .regularExpression)
      .split(separator: "\n").map(String.init)
  }

  private func mentionsWebsiteBilling(_ sentence: String) -> Bool {
    sentence.range(of: Self.websiteBillingPattern, options: [.regularExpression, .caseInsensitive]) != nil
  }

  func testWebsiteBillingWordingIsOnlyTheApprovedSentences() {
    let mentioning = TermsOfServiceContent.subscriptionClauses.flatMap(sentences).filter(mentionsWebsiteBilling)
    let unapproved = mentioning.filter { !Self.approvedWebsiteSentences.contains($0) }
    XCTAssertEqual(unapproved, [], "§22 website-billing sentence not on the allow-list")
    XCTAssertEqual(Set(mentioning), Self.approvedWebsiteSentences, "§22 is missing an approved website sentence")
    XCTAssertEqual(
      mentioning.count, Self.approvedWebsiteSentences.count, "expected each approved sentence exactly once")
  }

  func testAllowListCatchesUnapprovedWebsiteWording() {
    let hostile = [
      "You can subscribe on our website today.",
      "Website checkout is available now.",
      "Payments are processed by Helcim.",
      "Your card is charged monthly."
    ]
    for sentence in hostile {
      XCTAssertTrue(mentionsWebsiteBilling(sentence), sentence)
      XCTAssertFalse(Self.approvedWebsiteSentences.contains(sentence), sentence)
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

  func testAppStoreTimingRulesStayOutOfTheWebsiteParagraph() {
    let website = TermsOfServiceContent.subscriptionClauses.filter {
      $0.localizedCaseInsensitiveContains("on our website") && !$0.hasPrefix("(")
    }
    XCTAssertEqual(website.count, 1, "expected exactly one unlabeled website paragraph in §22")
    for paragraph in website {
      XCTAssertFalse(paragraph.contains("24 hours"), paragraph)
      XCTAssertFalse(paragraph.contains("end of the current billing period"), paragraph)
    }
    let timing = sentences(subscriptionText).filter {
      $0.contains("24 hours") || $0.contains("end of the current billing period")
    }
    XCTAssertFalse(timing.isEmpty, "App Store timing rules are missing from §22")
    for sentence in timing {
      XCTAssertFalse(mentionsWebsiteBilling(sentence), sentence)
    }
  }

  // MARK: - Whole Terms (content + view source): no processor but Stripe, never "TRC"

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

  func testTermsNameNoProcessorOtherThanStripe() throws {
    let terms = try wholeTermsSource()
    XCTAssertTrue(terms.contains("TermsOfServiceContent.subscriptionClauses"), "Terms view source not found")
    let others = ["Helcim", "PayPal", "Paddle", "Square", "Braintree", "Authorize.net", "Chargebee", "Lemon Squeezy"]
    for processor in others {
      XCTAssertNil(terms.range(of: processor, options: .caseInsensitive), processor)
    }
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
    XCTAssertTrue(subscriptionText.contains("The top plan covers 4 or more players."))
    XCTAssertTrue(subscriptionText.contains(
      "If one of your players is already covered as a Founding Family, you pay only the added-player price for the others."))
    XCTAssertTrue(subscriptionText.contains("Only a parent or guardian who is 18 or older can buy a subscription."))
    XCTAssertTrue(subscriptionText.contains(
      "To avoid being charged for the next period, cancel at least 24 hours before the current period ends."))
    XCTAssertTrue(subscriptionText.contains(
      "A trial needs no payment details and does not turn into a paid subscription by itself."))
    XCTAssertFalse(subscriptionText.contains("each sibling's family"))
    XCTAssertFalse(subscriptionText.contains("$6.49"))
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
