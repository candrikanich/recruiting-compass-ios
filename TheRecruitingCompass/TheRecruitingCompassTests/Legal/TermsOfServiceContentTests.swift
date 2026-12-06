import XCTest
@testable import TheRecruitingCompass

/// Mirrors web `tests/unit/pages/legal/termsCopy.spec.ts`: subscriptions are billed through Apple only until web
/// billing exists, so the website-billing wording must stay out of the Terms the app renders.
final class TermsOfServiceContentTests: XCTestCase {
  private var subscriptionText: String {
    ([TermsOfServiceContent.subscriptionsHeading] + TermsOfServiceContent.subscriptionClauses).joined(separator: " ")
  }

  func testBillsSubscriptionsThroughAppleOnly() {
    for phrase in ["purchased on our website", "payment processor", "website purchases"] {
      XCTAssertFalse(subscriptionText.localizedCaseInsensitiveContains(phrase), phrase)
    }
  }

  func testKeepsAppleBillingAndCancellationWording() {
    XCTAssertTrue(subscriptionText.contains(
      "Subscriptions are purchased through the Apple App Store and are billed and managed by Apple; cancel through "
        + "your Apple ID subscription settings. Cancellation takes effect at the end of the current billing period."
    ))
  }

  func testKeepsAppleRefundWording() {
    XCTAssertTrue(subscriptionText.contains("Refunds for App Store purchases are governed by Apple's policies."))
  }

  /// Mirrors web termsCopy.spec.ts "terms of service plans and prices (D4, D5)" (web#2042).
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
