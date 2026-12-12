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

  func testLastUpdatedIsDecember11_2026() {
    let parts = Calendar(identifier: .gregorian).dateComponents(
      [.year, .month, .day], from: LegalRevision.lastUpdated)
    XCTAssertEqual([parts.year, parts.month, parts.day], [2026, 12, 11])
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

  /// Terms moved to 2026-12-08 (web#2072, ios#770) without a Privacy Policy change.
  func testTermsRevisionIsDecember8_2026() {
    let parts = Calendar(identifier: .gregorian).dateComponents(
      [.year, .month, .day], from: LegalRevision.termsLastUpdated)
    XCTAssertEqual([parts.year, parts.month, parts.day], [2026, 12, 8])
  }

  /// Mirrors web privacyCopy.spec.ts "privacy policy copy: public profile and visitors" (web#2042).
  func testDisclosesPublicProfileAndVisitorData() throws {
    let collected = try text(of: "2. Information We Collect")
    XCTAssertTrue(collected.contains("Public Athlete Profile"))
    XCTAssertTrue(collected.contains("Information From Coaches and Other Visitors"))
    XCTAssertTrue(collected.contains(
      "A player aged 13 to 17 can publish it only after a parent or guardian has confirmed the account."))
    XCTAssertTrue(collected.contains("It never shows the player's email address or phone number."))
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
    XCTAssertTrue(body.contains("Only adult account holders can opt in: parents, and players who are 18 or older."))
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
      "For players under 18, athletic details and social links on the public profile are hidden by default, " +
        "and the player or family can turn them on."))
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

  /// App Store 3.1.1: Stripe is named neutrally, with none of the web policy's website-purchase wording.
  func testNamesStripeWithoutWebPurchaseWording() throws {
    XCTAssertTrue(try text(of: "5. Sharing Your Information")
      .contains("We also use Stripe to process payment and subscription data."))
    for phrase in ["on our website", "subscribe on", "Stripe handles that payment", "Stripe receives"] {
      XCTAssertFalse(allText.contains(phrase), phrase)
    }
  }

  func testNeverSaysTRC() {
    XCTAssertNil(allText.range(of: "\\bTRC\\b", options: .regularExpression))
  }
}
