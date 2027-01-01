import XCTest
@testable import TheRecruitingCompass

/// Drift guard: pins the text ported from the web `pages/legal/privacy.vue`. When the web policy changes,
/// port it into `PrivacyPolicyContent`, then update this fixture and `LegalRevision.lastUpdated` together.
final class PrivacyPolicyContentTests: XCTestCase {
  private let expectedHeadings = [
    "1. Introduction",
    "2. Information We Collect",
    "3. How We Use Your Information",
    "4. Third-Party Data Sources",
    "5. Sharing Your Information",
    "6. Data Security",
    "7. Data Retention",
    "8. Your Privacy Rights",
    "9. Cookies and Tracking Technologies",
    "10. Children's Privacy (COPPA)",
    "11. Third-Party Links",
    "12. Changes to This Privacy Policy",
    "13. Contact Us"
  ]

  private var allText: String {
    PrivacyPolicyContent.sections.flatMap { section in
      [section.heading] + section.blocks.flatMap(\.texts)
    }.joined(separator: "\n")
  }

  private func section(_ heading: String) throws -> PrivacyPolicyContent.Section {
    try XCTUnwrap(PrivacyPolicyContent.sections.first { $0.heading == heading })
  }

  private func text(of heading: String) throws -> String {
    try section(heading).blocks.flatMap(\.texts).joined(separator: "\n")
  }

  func testIntroUsesFullCompanyName() throws {
    let intro = try text(of: "1. Introduction")
    XCTAssertTrue(intro.hasPrefix("The Recruiting Compass (\"we,\""), intro)
  }

  func testSectionHeadingsMatchWebPolicy() {
    XCTAssertEqual(PrivacyPolicyContent.sections.map(\.heading), expectedHeadings)
  }

  func testLastUpdatedIsJanuary1_2027() {
    let parts = Calendar(identifier: .gregorian).dateComponents(
      [.year, .month, .day], from: LegalRevision.lastUpdated)
    XCTAssertEqual([parts.year, parts.month, parts.day], [2027, 1, 1])
  }

  /// Mirrors web's "Address Suggestions" item in Section 5 (web#2115).
  func testDisclosesNominatimAddressSuggestions() throws {
    let sharing = try text(of: "5. Sharing Your Information")
    XCTAssertTrue(sharing.contains(
      "Address Suggestions: When you type an address into a form, we send the text you typed to Nominatim, a " +
        "geocoding service run by the OpenStreetMap Foundation (nominatim.openstreetmap.org), to suggest matching " +
        "addresses. We send only the text you type, not your name or account details. Suggestions may be cached " +
        "for up to 24 hours under a hashed key, not under the address itself."))
  }

  func testDisclosesForwardedEmailsAndResendInboundRetention() throws {
    let collected = try text(of: "2. Information We Collect")
    XCTAssertTrue(collected.contains("Forwarded Emails: Emails you or a family member forward"))
    XCTAssertTrue(allText.contains(
      "Resend also receives the emails you forward to your family's Recruiting Compass address and passes them to us."))
    let retention = try text(of: "7. Data Retention")
    XCTAssertTrue(retention.contains(
      "Our email provider, Resend, also keeps a copy of each email it receives for 30 days, and that copy cannot be " +
        "deleted sooner."))
  }

  func testTermsRevisionIsDecember29_2026() {
    let parts = Calendar(identifier: .gregorian).dateComponents(
      [.year, .month, .day], from: LegalRevision.termsLastUpdated)
    XCTAssertEqual([parts.year, parts.month, parts.day], [2026, 12, 29])
  }

  /// Mirrors web privacyCopy.spec.ts "privacy policy copy: public profile and visitors" (web#2042).
  func testDisclosesPublicProfileAndVisitorData() throws {
    let collected = try text(of: "2. Information We Collect")
    XCTAssertTrue(collected.contains("Public Athlete Profile"))
    XCTAssertTrue(collected.contains("Information From Coaches and Other Visitors"))
    XCTAssertTrue(collected.contains(
      "An athlete aged 13 to 17 can publish it only after a parent or guardian has confirmed the account."))
    XCTAssertTrue(collected.contains("It never shows the athlete's email address or phone number."))
    XCTAssertTrue(collected.contains("along with their IP address and user agent to prevent spam."))
    XCTAssertTrue(collected.contains("height and weight"))
    XCTAssertFalse(allText.contains("Health, medical, or injury information"))
  }

  /// The app shows fit signals (personal fit, academic comparison), never a numeric Fit Score.
  func testDescribesFitSignalsNotFitScore() throws {
    XCTAssertNil(allText.range(of: "fit score", options: .caseInsensitive))
    XCTAssertTrue(try text(of: "3. How We Use Your Information").contains(
      "To show fit signals — how a school matches your location, campus size, and cost preferences, and how " +
        "your SAT or ACT scores compare with its published ranges — based on your profile data and publicly " +
        "available school information"))
    XCTAssertTrue(try text(of: "2. Information We Collect").contains(
      "(for example, to enforce age eligibility and show academic fit signals)"))
  }

  func testMarketingEmailsSubsectionDescribesAdultOptIn() throws {
    let uses = try section("3. How We Use Your Information")
    XCTAssertTrue(uses.blocks.contains(.subheading("Marketing Emails")))
    let body = try text(of: "3. How We Use Your Information")
    XCTAssertTrue(body.contains("Only adult account holders can opt in: parents, and athletes who are 18 or older."))
    XCTAssertTrue(body.contains("Settings → Notifications"))
    XCTAssertTrue(body.contains("Every marketing email includes an unsubscribe link."))
    XCTAssertTrue(body.contains("We do not use open or click tracking in our emails."))
    XCTAssertTrue(body.contains("The form is for parents and guardians of high school athletes."))
  }

  func testResendIsDisclosedInMarketingAndSharing() throws {
    XCTAssertTrue(try text(of: "3. How We Use Your Information").contains("We use Resend, an email service provider"))
    XCTAssertTrue(try text(of: "5. Sharing Your Information").contains("We use Resend to deliver email"))
  }

  func testThirdPartyAdvertisingSentenceIsScoped() throws {
    XCTAssertTrue(try text(of: "4. Third-Party Data Sources")
      .contains("with third parties for their own advertising or marketing purposes."))
  }

  func testChildrenSectionStatesNoMarketingToUnder18() throws {
    XCTAssertTrue(try text(of: "10. Children's Privacy (COPPA)")
      .contains("We do not send marketing email to users under 18."))
  }

  func testContactBlockHasMailingAddress() {
    XCTAssertEqual(PrivacyPolicyContent.contact.name, "The Recruiting Compass LLC")
    XCTAssertEqual(PrivacyPolicyContent.contact.address, "34125 Center Ridge Rd #1012\nNorth Ridgeville, OH 44039")
    XCTAssertEqual(PrivacyPolicyContent.contact.privacyEmail, "privacy@therecruitingcompass.com")
    XCTAssertEqual(PrivacyPolicyContent.contact.supportEmail, "support@therecruitingcompass.com")
  }

  // MARK: - Payment parties (ios#698, web#1930)

  func testNoLongerClaimsNoPaymentProcessor() {
    XCTAssertFalse(allText.contains("no payment processor"))
    XCTAssertFalse(allText.contains("Financial data or payment card information"))
  }

  func testStatesApplePaymentCardHandling() throws {
    XCTAssertTrue(try text(of: "2. Information We Collect").contains(
      "Payment card or bank details. We never see or store your payment card number. Apple handles billing for " +
        "purchases made in the iOS app."))
  }

  func testCollectsPurchaseAndSubscriptionData() throws {
    XCTAssertTrue(try text(of: "2. Information We Collect").contains(
      "Purchase and Subscription Data: If a parent buys a subscription in the iOS app, we and RevenueCat receive " +
        "your purchase history, subscription status, and purchase receipt, linked to your account. Only parents " +
        "and guardians can buy a subscription. Athletes do not create a RevenueCat customer record."))
  }

  func testNamesRevenueCatAndAppleAsServiceProviders() throws {
    let sharing = try text(of: "5. Sharing Your Information")
    XCTAssertTrue(sharing.contains(
      "We use RevenueCat to manage subscriptions. It receives your account ID, your purchase history and " +
        "subscription status, the purchase receipt, a device identifier, and your IP address, device model and " +
        "operating system version. RevenueCat uses this data on our behalf to validate purchases and prevent " +
        "fraud, to unlock your subscription, and to give us subscription analytics. It does not use it to track " +
        "you or for advertising. Apple is the billing party for purchases in the iOS app and handles payment " +
        "under its own privacy policy."))
  }

  func testListsRevenueCatAmongThirdPartyProviders() throws {
    let cookies = try text(of: "9. Cookies and Tracking Technologies")
    XCTAssertTrue(cookies.contains("RevenueCat (subscription management)"))
    XCTAssertTrue(cookies.contains(
      "These providers process usage, purchase, and device data on our behalf. Sentry, PostHog, and Vercel are " +
        "not permitted to use it for their own purposes. RevenueCat uses purchase data only for the purposes " +
        "described in Section 5 and does not use it to track you or for advertising."))
    XCTAssertFalse(cookies.contains("These providers process usage and device data on our behalf"))
  }

  func testRetentionCoversPurchaseDataAndAppleCancelLink() throws {
    let retention = try text(of: "7. Data Retention")
    XCTAssertTrue(retention.contains(
      "we also have PostHog delete your analytics profile, Resend remove you from our email list, and RevenueCat " +
        "delete your customer record, and the account is not deleted until they have."))
    XCTAssertTrue(retention.contains(
      "Purchase and subscription data: Kept while your account is active. After your account is deleted we keep " +
        "a record of subscription events (event type, dates, Apple's transaction ID and refund status), no " +
        "longer linked to your account, so refunds and renewals stay correct. Deleting your account deletes " +
        "your RevenueCat customer record. It does not cancel an Apple subscription, so cancel it first in your " +
        "Apple account settings (how to cancel: https://support.apple.com/en-us/118428)."))
  }

  /// Mirrors web privacyCopy.spec.ts "privacy policy copy: retention limits" (web#2484).
  func testRetentionLimitsMatchWeb() throws {
    let retention = try text(of: "7. Data Retention")
    for sentence in [
      "Public profile visits: We delete the record of each visit after 12 months. The number of times a personal " +
        "link was opened stays with the profile.",
      "Contact form: We erase the visitor's IP address and user agent after 30 days. The message stays while the " +
        "athlete's account exists.",
      "Help page feedback: We delete it after 24 months.",
      "Audit logs: We keep security- and account-related audit logs for up to one year, and records of actions our " +
        "administrators take for up to two years, for fraud prevention and legal compliance purposes."
    ] {
      XCTAssertTrue(retention.contains(sentence), sentence)
    }
  }

  func testExportNoteMentionsSubscriptionDetails() throws {
    XCTAssertTrue(try text(of: "8. Your Privacy Rights").contains(
      "Your export includes your subscription details. Your full purchase history and receipts are available " +
        "from Apple."))
  }

  func testRemovedLegacyMarketingWordingIsGone() {
    XCTAssertFalse(allText.contains("promotional information about paid features"))
  }

  // MARK: - Web parity (ios#785)

  func testUsesOperateAndImproveWording() throws {
    XCTAssertTrue(try text(of: "2. Information We Collect")
      .contains("We use this information solely to operate and improve the Service"))
  }

  func testMinorsParagraphMatchesWebAndHidesAthleticDetailsByDefault() throws {
    let rights = try text(of: "8. Your Privacy Rights")
    XCTAssertTrue(rights.contains("For any user we know to be under 18, we do not sell their personal data"))
    XCTAssertTrue(rights.contains("reasonably necessary to provide and improve the Service."))
    XCTAssertTrue(rights.contains(
      "For athletes under 18, athletic details and social links on the public profile are hidden by default, " +
        "and the athlete or family can turn them on."))
  }

  func testAnalyticsOptOutPointsToSettingsPrivacy() throws {
    let cookies = try text(of: "9. Cookies and Tracking Technologies")
    XCTAssertTrue(cookies.contains(
      "You can turn off product analytics at any time with the Share usage analytics switch under " +
        "Settings → Privacy."))
    XCTAssertTrue(cookies.contains("Error monitoring stays on."))
    XCTAssertTrue(try text(of: "8. Your Privacy Rights").contains("Settings → Privacy → Share usage analytics"))
    XCTAssertFalse(allText.contains("My Profile"))
  }

  /// ios#811: the iOS policy never names Stripe (App Review 3.1.1); Apple and RevenueCat are the only payment parties.
  func testNeverNamesStripe() throws {
    XCTAssertFalse(allText.localizedCaseInsensitiveContains("stripe"))
    for phrase in ["on our website", "subscribe on", "Stripe handles that payment", "Stripe receives"] {
      XCTAssertFalse(allText.contains(phrase), phrase)
    }
  }

  // MARK: - Round-2 wording (web#2211, #2213; ios#811)

  func testPublicProfileCanBeUnpublishedByParentOrPlayer() throws {
    let collected = try text(of: "2. Information We Collect")
    XCTAssertTrue(collected.contains("We ask search engines not to index it. A parent or the athlete can unpublish it."))
    XCTAssertFalse(collected.contains("The athlete can unpublish it at any time."))
  }

  func testDeletedAccountsSentenceMatchesWeb() throws {
    let retention = try text(of: "7. Data Retention")
    XCTAssertTrue(retention.contains(
      "Deleted accounts: Following an account deletion request, your personal data is deleted within 30 days of " +
        "your request. You may cancel a deletion request within that 30-day window. Information you added for a " +
        "family that still has other members stays with that family. When the account is deleted,"))
    XCTAssertFalse(retention.contains("purged within 30 days"))
  }

  func testOtherEmailsNoLongerSaysSomeEmailsLackUnsubscribe() throws {
    let text = try text(of: "3. How We Use Your Information")
    XCTAssertFalse(text.contains("They have no unsubscribe link."))
    XCTAssertFalse(text.contains("Follow-up reminders and event alerts do not."))
  }

  func testOtherEmailsWeSendSectionListsReminderSwitches() throws {
    let uses = try section("3. How We Use Your Information")
    XCTAssertTrue(uses.blocks.contains(.subheading("Other Emails We Send")))
    let text = try text(of: "3. How We Use Your Information")
    for fragment in [
      "These emails are not marketing. Each non-transactional email has an unsubscribe link.",
      "Deadline alerts: Sent to athletes, on by default. Turn them off with the switch under Settings → Notifications.",
      "Weekly digest: Sent to athletes, on by default. Turn it off with the switch under Settings → Notifications.",
      "Follow-up reminders and event alerts: Sent to athletes, on by default. " +
        "Turning off their switch under Settings → Notifications stops both the app notification and the email.",
      "Onboarding reminder: One email, 3 to 7 days after signup, to an athlete or parent who has finished less than " +
        "half of the getting-started checklist. It has no switch in Settings.",
      "Trial notices: Sent when a family's free trial starts, as it nears its end, and when it ends. They go to " +
        "one parent in the family, or to the first member added if the family has no parent. They have no switch " +
        "in Settings.",
      "Athletes include those under 18, so these emails can reach minors. Using an unsubscribe link stops the " +
        "emails that carry one. We still send emails about your account, such as email verification and " +
        "security notices."
    ] {
      XCTAssertTrue(text.contains(fragment), fragment)
    }
  }

  func testRevenueCatSubscriptionStatusEntryIsAppleOnly() throws {
    let sharing = try text(of: "5. Sharing Your Information")
    XCTAssertTrue(sharing.contains(
      "RevenueCat manages your subscription status. It receives purchase and subscription information, never " +
        "your card number."))
    XCTAssertTrue(try text(of: "9. Cookies and Tracking Technologies").contains(
      "Apple (billing for iOS purchases) handles payment under its own privacy policy, as described in Section 5."))
  }

  /// 3.1.1: web's website-purchase sentences are not ported.
  func testNoWebsitePurchaseWording() {
    for phrase in [
      "Link, Stripe's secure checkout", "Stripe Managed Payments", "merchant of record", "website purchase",
      "website subscription", "for a website", "Stripe or", "from Link", "through Link", "Stripe and Link",
      "Stripe, including Link", "If you subscribe on our website", "in the iOS app or on our website"
    ] {
      XCTAssertFalse(allText.contains(phrase), phrase)
    }
    XCTAssertNil(allText.range(of: #"\bLink\b"#, options: .regularExpression), "Privacy must not name Link")
  }

  func testNeverSaysTRC() {
    XCTAssertNil(allText.range(of: "\\bTRC\\b", options: .regularExpression))
  }
}
