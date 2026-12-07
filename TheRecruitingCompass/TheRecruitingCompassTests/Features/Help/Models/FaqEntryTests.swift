import XCTest
@testable import TheRecruitingCompass

final class FaqEntryTests: XCTestCase {
  // App Review 3.1.1: 1.0 has no in-app purchase, so the app must not quote prices for plans it can't sell.
  // Apple's 2026-10-16 rejection asked to "ensure paid plans are available to purchase" — a price in the FAQ
  // invites exactly that reading.
  func test_noFaqEntryQuotesAPrice() {
    let pricePattern = try! NSRegularExpression(pattern: #"\$\s?\d|/\s?(year|yr|month|mo)\b"#, options: .caseInsensitive)
    for entry in FaqEntries.all {
      for text in [entry.question, entry.answer] {
        let range = NSRange(text.startIndex..., in: text)
        XCTAssertNil(
          pricePattern.firstMatch(in: text, range: range),
          "FAQ '\(entry.id)' quotes a price: \(text)"
        )
      }
    }
  }

  // Same 3.1.1 rule, scoped to the billing surfaces: the Plan screen's founding text and footer, and Terms
  // section 22. Other Terms sections (e.g. the liability cap) legitimately quote amounts.
  func test_planScreenAndTermsBillingQuoteNoPrice() {
    let pricePattern = try! NSRegularExpression(
      pattern: #"\$\s?\d|\d+(\.\d+)?\s?(USD|dollars?)|/\s?(year|yr|month|mo)\b|per\s+(year|month)"#,
      options: .caseInsensitive)
    let texts = [PlanView.footerCopy, PlanView.foundingCopy, TermsOfServiceContent.subscriptionsHeading]
      + TermsOfServiceContent.subscriptionClauses
    for text in texts {
      let range = NSRange(text.startIndex..., in: text)
      XCTAssertNil(pricePattern.firstMatch(in: text, range: range), "quotes a price: \(text)")
    }
  }

  // Mirrors canonicalIds in web's tests/unit/components/Help/faqEntries.spec.ts; the canonical FAQ is web's
  // components/Help/faqEntries.ts. Same ids, same order.
  private let canonicalIds = [
    "cost",
    "availability",
    "web-vs-ios",
    "sports",
    "calendars",
    "templates",
    "recruiting-service",
    "family",
    "family-required",
    "privacy",
    "too-early",
    "different",
    "why-no-athletic-fit",
    "template-hidden",
    "task-locked",
    "share-document"
  ]

  func test_matchesCanonicalFaqIdsAndOrder() {
    XCTAssertEqual(FaqEntries.all.map(\.id), canonicalIds)
  }

  // Mirrors web faqEntries.ts `family` byte for byte (web#1398). Each family has one athlete.
  func test_familyEntryMatchesCanonicalCopy() {
    let family = FaqEntries.all.first { $0.id == "family" }
    XCTAssertEqual(
      family?.answer,
      "Yes. Parents and athletes join one family account — by email invite or Family Code — and see the same "
        + "schools, coaches, interactions, and timeline. Each family is built around one athlete; a parent with more "
        + "than one athlete joins each athlete's family and switches between them from the header."
    )
  }

  // Web faqEntries.ts `cost` (web#1642) minus its prices, which the App Review 3.1.1 guard above keeps out of the app.
  func test_costEntryDescribesPerPlayerPricingAndFoundingClose() {
    let cost = FaqEntries.all.first { $0.id == "cost" }
    XCTAssertEqual(
      cost?.answer,
      "It's free right now. Every family that signs up by January 31, 2027 keeps full access free for "
        + "life — no card, no catch. Sibling families added to a founding family by January 31, 2027 are free for "
        + "life too. After the founding window closes, new families get a 30-day free trial, then pricing is per "
        + "player: each player's family has its own plan, and each sibling's family costs less."
    )
  }

  // web#2053 / PR #2066: the founding promise is dated; the undated wording must not return.
  func test_costEntryDatesFoundingPromiseAndDropsUndatedWording() {
    let answer = FaqEntries.all.first { $0.id == "cost" }?.answer ?? ""
    XCTAssertTrue(answer.contains("Every family that signs up by January 31, 2027 keeps full access free for life"))
    XCTAssertFalse(answer.contains("during our founding period"))
    XCTAssertFalse(answer.contains("TRC"))
  }

  // Chris's 2026-10-23 decision: "Family Code" is a proper noun in all user-facing copy.
  func test_noFaqEntryUsesLowercaseFamilyCode() {
    for entry in FaqEntries.all {
      for text in [entry.question, entry.answer] {
        let withoutCanonical = text.replacingOccurrences(of: "Family Code", with: "")
        XCTAssertNil(
          withoutCanonical.range(of: "family code", options: .caseInsensitive),
          "FAQ '\(entry.id)' must spell it 'Family Code': \(text)"
        )
      }
    }
  }

  func test_familyRequiredEntryMatchesCanonicalJoinWording() {
    let answer = FaqEntries.all.first { $0.id == "family-required" }?.answer
    XCTAssertTrue(answer?.hasSuffix("or join with a Family Code.") ?? false, answer ?? "entry missing")
  }
}
