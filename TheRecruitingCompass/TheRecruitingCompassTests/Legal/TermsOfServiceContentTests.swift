import XCTest
@testable import TheRecruitingCompass

/// Mirrors web `tests/unit/pages/legal/termsCopy.spec.ts` at Terms revision 2026-12-15 (web#2209, #2211, #2213) with
/// the App Review 3.1.1 deviation decided in ios#770 / ios#782 / ios#811: the in-app Terms name Apple as the only
/// seller. Web's website-purchase wording (Stripe, Link, Managed Payments, the website paragraph of §22(e), the
/// website halves of (f), (h) and (j)) is omitted, and the in-app Terms never point to a purchase outside the
/// App Store.
/// Listing the US plan prices is allowed (Chris, 2026-12-15).
final class TermsOfServiceContentTests: XCTestCase {
  private var subscriptionText: String {
    ([TermsOfServiceContent.subscriptionsHeading] + TermsOfServiceContent.subscriptionClauses
      + [TermsOfServiceContent.paymentPartiesIntro] + TermsOfServiceContent.paymentParties).joined(separator: " ")
  }

  private var allContentText: String {
    TermsOfServiceContent.allText
  }

  // MARK: - Section 22, web Terms 2026-12-15 minus the website wording (ios#811)

  private static let expectedSection22A =
    "(a) Founding Families. A family account created on or before January 31, 2027 (Eastern Time) is a \"Founding " +
    "Family.\" A family account created later also becomes a Founding Family when a parent or guardian joins it " +
    "who, at that time, is a parent or guardian in a Founding Family they joined on or before that date. A " +
    "Founding Family keeps full access at no charge for as long as the family account stays active and we offer " +
    "the Service. A family account that is deleted and created again after January 31, 2027 is not a Founding " +
    "Family."

  private static let expectedSection22B =
    "(b) Who can subscribe. Only a parent or guardian who is 18 or older can buy a subscription. Athletes cannot " +
    "buy one."

  private static let expectedSection22C =
    "(c) Plans and prices. A subscription is priced by the number of athletes it covers. One athlete costs $99/year " +
    "or $12.99/month. Two athletes cost $147.99/year or $19.49/month. These are US prices. For three or more " +
    "athletes, email support@therecruitingcompass.com and we will work out a plan with you. A Founding Family, as " +
    "described in (a), stays free, including any athletes added to it. The plan, price, and billing period are " +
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

  private static let expectedPaymentIntro = "Who handles your payment."

  private static let expectedPaymentParties = [
    "iOS app: Apple is the seller and billing party. Your Apple ID is charged, and you manage, cancel, and ask " +
      "for refunds through Apple.",
    "Subscription status: RevenueCat manages your subscription status. It receives purchase and subscription " +
      "information, never your card number."
  ]

  private static let expectedSection22F =
    "(f) Refunds. Refunds for App Store purchases are governed by Apple's policies, and you request them from " +
    "Apple. We do not give prorated refunds for a partial billing period unless the law requires one. Cancelling " +
    "stops your next renewal; it does not refund a period you have already paid for."

  private static let expectedSection22G =
    "(g) Free trials and read-only access. A family account created after January 31, 2027 starts with a free " +
    "trial of at least 30 days. A trial needs no payment details and does not turn into a paid subscription by " +
    "itself. When a trial or subscription ends, your family account becomes read-only: you can view and export " +
    "your data and mark tasks complete, but you cannot add or change your other recruiting information. Your " +
    "public athlete profile is hidden while your subscription is inactive and returns when you renew. You can " +
    "unpublish it at any time."

  private static let expectedSection22H =
    "(h) Price changes. We will give existing subscribers notice of a price change as required by law and, for " +
    "App Store subscriptions, by Apple's rules."

  private static let expectedSection22I =
    "(i) Your data. When a subscription lapses, your data stays. You can still view it, export it, or delete " +
    "your account. Section 14 continues to apply."

  private static let expectedSection22J =
    "(j) Closing your account. If we close your account without cause, App Store refunds go through Apple."

  /// The paragraphs `TermsOfServiceView` renders for §22 (a) through (j), one `LegalBodyText` each, in order.
  private static let expectedSection22Paragraphs = [
    expectedSection22A, expectedSection22B, expectedSection22C, expectedSection22D, expectedSection22E,
    expectedSection22F, expectedSection22G, expectedSection22H, expectedSection22I, expectedSection22J
  ]

  private func clause(_ label: String) throws -> String {
    try XCTUnwrap(
      TermsOfServiceContent.subscriptionClauses.first { $0.hasPrefix("(\(label)) ") }, "no §22(\(label)) paragraph")
  }

  func testSection22HeadingIsUnchanged() {
    XCTAssertEqual(TermsOfServiceContent.subscriptionsHeading, "22. Subscriptions and Payments")
  }

  func testSection22ClausesMatchExpectedExactly() throws {
    for (label, expected) in zip(
      ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"], Self.expectedSection22Paragraphs) {
      XCTAssertEqual(try clause(label), expected, "§22(\(label))")
    }
  }

  func testSection22PaymentListIsAppleOnly() {
    XCTAssertEqual(TermsOfServiceContent.paymentPartiesIntro, Self.expectedPaymentIntro)
    XCTAssertEqual(TermsOfServiceContent.paymentParties, Self.expectedPaymentParties)
  }

  func testSection22HasExactlyTenClausesInOrder() {
    let clauses = TermsOfServiceContent.subscriptionClauses
    XCTAssertEqual(clauses.count, 10)
    XCTAssertEqual(
      clauses.map { String($0.prefix(4)) },
      ["(a) ", "(b) ", "(c) ", "(d) ", "(e) ", "(f) ", "(g) ", "(h) ", "(i) ", "(j) "])
    XCTAssertEqual(clauses, Self.expectedSection22Paragraphs)
  }

  // MARK: - 3.1.1: nothing about buying outside the App Store (Must never)

  /// Web names Stripe, Link (Stripe's checkout, "LINK.COM*" on statements) and Managed Payments for website purchases.
  /// This guard fails if any of it is ported into the in-app Terms.
  func testTermsNeverMentionWebsitePurchasePaths() {
    let banned = [
      "stripe", "managed payments", "link.com", "sold through", "our website", "website subscription",
      "on our website", "plan page", "merchant of record", "outside the app"
    ]
    for phrase in banned {
      XCTAssertFalse(allContentText.localizedCaseInsensitiveContains(phrase), "Terms must not contain \(phrase)")
    }
    // "Link" as a payment name: whole word, case-sensitive, so "link" in "the link" or "linked" stays allowed.
    XCTAssertNil(allContentText.range(of: #"\bLink\b"#, options: .regularExpression), "Terms must not name Link")
    XCTAssertNil(allContentText.range(of: #"\bLink[ ,.]"#, options: .regularExpression))
  }

  func testRetiredPricingIsGone() {
    for phrase in [
      "$49", "$6.49", "$6.50", "sibling's family", "each added athlete costs less", "added-player price",
      "4 or more athletes", "rounded to the nearest App Store price", "at least 30 days' notice before a price change"
    ] {
      XCTAssertFalse(allContentText.contains(phrase), phrase)
    }
  }

  func testBillsSubscriptionsThroughAppleOnly() {
    for phrase in ["website", "payment processor", "Plan page"] {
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

  // MARK: - Round-2 wording (web#2211, #2213)

  func testSection1ScopeNamesWebsiteIosAppAndRelatedServices() {
    XCTAssertTrue(TermsOfServiceContent.agreementClauses[0].contains(
      "The Recruiting Compass website, iOS app, and related services (the \"Service\")"))
    XCTAssertFalse(TermsOfServiceContent.agreementClauses[0].contains("The Recruiting Compass service (\"Service\")"))
  }

  func testPrivacyPreambleMatchesWeb() {
    XCTAssertEqual(
      TermsOfServiceContent.privacyPreamble,
      "Please also review our Privacy Policy, which is incorporated by reference into these Terms.")
  }

  func testSection1FirstParagraphMatchesWebExactly() {
    XCTAssertEqual(
      TermsOfServiceContent.agreementClauses[0],
      "By accessing and using The Recruiting Compass website, iOS app, and related services (the \"Service\"), " +
        "you agree to be bound by these Terms and Conditions. If you do not agree to abide by the above, please " +
        "do not use this service.")
    XCTAssertFalse(TermsOfServiceContent.agreementClauses[0].contains("accessing or using"))
    XCTAssertFalse(TermsOfServiceContent.agreementClauses[0].contains("do not use our Service"))
  }

  /// Web's paragraph order: Delegation comes before the class-action waiver, so its "waiver below" is correct.
  func testSection12ParagraphOrderMatchesWeb() {
    let prefixes = [
      "Informal resolution first.", "Any dispute, claim", "Delegation.", "Arbitration fees.", "Mass filings.",
      "Jury-trial waiver", "Class Action Waiver:", "Severability of this waiver.", "This arbitration provision",
      "Your right to opt out:", "Minors:", "Court for intellectual property."
    ]
    let clauses = TermsOfServiceContent.arbitrationClauses
    XCTAssertEqual(clauses.count, prefixes.count)
    for (clause, prefix) in zip(clauses, prefixes) {
      XCTAssertTrue(clause.hasPrefix(prefix), "expected \(prefix) but found \(clause.prefix(30))")
    }
    XCTAssertTrue(clauses[2].hasSuffix("the enforceability of the class-action waiver below."))
    XCTAssertFalse(clauses.contains { $0.contains("waiver above.") && $0.hasPrefix("Delegation") })
  }

  func testSomeStatesLinesInSections3And4() {
    XCTAssertTrue(TermsOfServiceContent.disclaimerClauses.contains(
      "Some states do not allow limits on implied warranties, so some of these limits may not apply to you."))
    XCTAssertTrue(TermsOfServiceContent.limitationsClauses.contains(
      "Some states do not allow limits on certain damages or liability, so some of these limits may not apply to you."))
  }

  func testSection7PriceNoticeSectionControls() {
    XCTAssertTrue(TermsOfServiceContent.modificationsClauses.contains(
      "For price changes, the notice terms in Section 22(h) control over this section."))
  }

  func testSection11NamesEachWayAParentAgreesForAMinor() {
    XCTAssertTrue(TermsOfServiceContent.minorsClause.contains(
      "A parent or guardian must agree to these Terms on the minor's behalf by confirming the minor's account, " +
        "either through the link we email them or in the app, or by inviting the minor to their family from an " +
        "account with a verified email address."))
    XCTAssertTrue(allContentText.contains(TermsOfServiceContent.minorsClause))
  }

  func testSection12MinorOptOutAndIntellectualPropertyCarveOut() {
    XCTAssertTrue(TermsOfServiceContent.arbitrationClauses.contains(
      "Minors: A parent or guardian may opt a minor out of this arbitration agreement and class-action waiver in " +
        "the same way, on the minor's behalf, within 30 days of first accepting these Terms for the minor."))
    XCTAssertTrue(TermsOfServiceContent.arbitrationClauses.contains(
      "Court for intellectual property. Either party may ask a court for an injunction to stop misuse of its " +
        "intellectual property, without first going through informal resolution or arbitration."))
  }

  func testSection13DeletionWithin31DaysIsCancellableAndKeepsAppStoreSubscription() {
    XCTAssertTrue(TermsOfServiceContent.terminationClauses.contains(
      "If you delete your account, we delete your personal data within 31 days of your request. You can cancel " +
        "the deletion during the first 30 days. Information you added for a family that still has other members stays " +
        "with that family. Deleting your account does not cancel an App Store subscription. Cancel it in your " +
        "Apple ID settings first."))
  }

  func testSection14PublicProfileAndContactForm() {
    let text = TermsOfServiceContent.userContentClauses.joined(separator: " ")
    XCTAssertTrue(text.contains(
      "Public athlete profile. If your family publishes an athlete profile, anyone who has its link can see it, " +
        "without an account. Publish only what you are comfortable sharing. A parent or the athlete can unpublish " +
        "the profile in the app while your family account can make changes. Deleting the athlete's account also " +
        "takes it down."))
    XCTAssertTrue(text.contains(
      "Contact form. A coach or other visitor can send a message through the contact form on a public athlete " +
        "profile. We receive and store that message, and pass it to the athlete's family through the Service."))
  }

  func testSection17PromotionalEmailIsAdultOptInAndReminderSwitch() {
    let text = TermsOfServiceContent.emailClauses.joined(separator: " ")
    XCTAssertTrue(text.contains(
      "We send promotional emails, such as product updates, recruiting tips, and information about paid features, " +
        "only to adults who opt in. We do not send them to anyone under 18."))
    XCTAssertTrue(text.contains(
      "which stops both the app notification and the email."))
    XCTAssertFalse(text.contains("You may also receive non-transactional emails such as product updates"))
  }

  func testSection17SaysEachNonTransactionalEmailHasUnsubscribeLink() {
    let text = TermsOfServiceContent.emailClauses.joined(separator: " ")
    XCTAssertTrue(text.contains(
      "Reminders and digests are non-transactional emails. They include follow-up reminders, event alerts, " +
        "deadline alerts, and the weekly digest. They are on until you turn them off. Each non-transactional " +
        "email has an unsubscribe link. You can also turn them off with their switches under Settings → " +
        "Notifications, which stops both the app notification and the email."))
    XCTAssertFalse(text.contains("Follow-up reminders and event alerts have no unsubscribe link."))
  }

  func testSection18IndemnityIsNarrower() {
    XCTAssertEqual(TermsOfServiceContent.indemnificationClauses, [
      "You agree to indemnify, defend, and hold harmless The Recruiting Compass and its officers, directors, " +
        "employees, contractors, and agents from and against any and all claims, liabilities, damages, losses, " +
        "and expenses (including reasonable attorneys' fees) arising out of: (a) your breach of these Terms; (b) " +
        "your misuse of the Service; or (c) your infringement of any intellectual property or other rights of any " +
        "third party through your use of the Service."
    ])
  }

  func testSection23AdditionalTermsForTheIosAppHasEveryAppleMinimumTerm() {
    XCTAssertEqual(TermsOfServiceContent.iosHeading, "23. Additional Terms for the iOS App")
    XCTAssertEqual(TermsOfServiceContent.iosIntro, "These terms apply only if you use the iOS app.")
    XCTAssertEqual(TermsOfServiceContent.iosTerms.map { $0.prefix(while: { $0 != ":" }) }, [
      "Who the agreement is with", "License", "Support", "Warranty", "Claims", "Export and sanctions", "Contact",
      "Other agreements", "Apple as a third party"
    ])
    let text = TermsOfServiceContent.iosTerms.joined(separator: " ")
    for fragment in [
      "These Terms are between you and The Recruiting Compass LLC, not Apple.",
      "You may use it only on Apple-branded products that you own or control, as the App Store Usage Rules allow.",
      "Apple has no duty to provide either.",
      "Apple will refund the purchase price of the app, if any.",
      "We, not Apple, are also responsible for investigating and defending a third-party claim that the iOS app " +
        "infringes intellectual property.",
      "\"terrorist supporting\" country",
      "34125 Center Ridge Rd #1012, North Ridgeville, OH 44039",
      "such as your wireless data service agreement",
      "Apple and its subsidiaries are third-party beneficiaries of these Terms as they apply to the iOS app. Once " +
        "you accept these Terms, Apple may enforce them against you."
    ] {
      XCTAssertTrue(text.contains(fragment), fragment)
    }
  }

  func testContactMovesToSection24() {
    XCTAssertEqual(TermsOfServiceContent.contactHeading, "24. Contact Information")
    XCTAssertFalse(allContentText.contains("23. Contact Information"))
  }

  func testSectionHeadingsAreNumberedInOrder() {
    XCTAssertEqual(
      [TermsOfServiceContent.fitSignalsHeading, TermsOfServiceContent.subscriptionsHeading,
       TermsOfServiceContent.iosHeading, TermsOfServiceContent.contactHeading].map { $0.prefix(2) },
      ["16", "22", "23", "24"])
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

  /// Source with `//` comment lines dropped: the doc comment on `TermsOfServiceContent` records the omitted
  /// website wording by name, which is the point of that comment.
  private func wholeTermsSource() throws -> String {
    try Self.termsSourceFiles.map { try String(contentsOf: $0, encoding: .utf8) }
      .joined(separator: "\n")
      .split(separator: "\n", omittingEmptySubsequences: false)
      .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
      .joined(separator: "\n")
  }

  /// The view file renders sections 2 through 21 inline, so the 3.1.1 guard reads its source too.
  func testTermsSourceNeverNamesStripeOrLink() throws {
    let terms = try wholeTermsSource()
    XCTAssertFalse(terms.localizedCaseInsensitiveContains("stripe"))
    XCTAssertNil(terms.range(of: #"\bLink\b"#, options: .regularExpression))
  }

  func testTermsNeverSayTRC() throws {
    let terms = try wholeTermsSource()
    XCTAssertNil(terms.range(of: #"\bTRC\b"#, options: .regularExpression))
    XCTAssertNil(subscriptionText.range(of: #"\bTRC\b"#, options: .regularExpression))
  }

  // MARK: - Plans and prices (mirrors web termsCopy.spec.ts D4, D5; web#2042, web#2213)

  func testPricesByPlayerCountMatchTheTwoPlans() {
    XCTAssertTrue(subscriptionText.contains("One athlete costs $99/year or $12.99/month."))
    XCTAssertTrue(subscriptionText.contains("Two athletes cost $147.99/year or $19.49/month."))
    XCTAssertTrue(subscriptionText.contains("These are US prices."))
    XCTAssertTrue(subscriptionText.contains(
      "For three or more athletes, email support@therecruitingcompass.com and we will work out a plan with you."))
    XCTAssertTrue(subscriptionText.contains("Only a parent or guardian who is 18 or older can buy a subscription."))
    XCTAssertTrue(subscriptionText.contains(
      "To avoid being charged for the next period, cancel at least 24 hours before the current period ends."))
    XCTAssertTrue(subscriptionText.contains(
      "A trial needs no payment details and does not turn into a paid subscription by itself."))
    let denied = [
      "billed per family", "every member", "whole family",
      "sibling athlete", "first athlete", "additional sibling"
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
