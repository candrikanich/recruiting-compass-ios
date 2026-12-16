import XCTest
@testable import TheRecruitingCompass

final class FaqEntryTests: XCTestCase {
  // Chris approved listing the US plan prices in the app on 2026-12-15 (ios#811); App Review 3.1.1 still bars
  // any other amount and any website purchase wording. Every dollar amount on a billing surface must be one of
  // the four approved plan prices.
  private static let approvedPrices: Set<String> = ["$99", "$12.99", "$147.99", "$19.49"]

  private func dollarAmounts(in text: String) -> [String] {
    let pattern = try! NSRegularExpression(pattern: #"\$\s?\d+(\.\d+)?"#)
    return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
      Range(match.range, in: text).map { String(text[$0]) }
    }
  }

  func test_noFaqEntryQuotesAnythingButTheApprovedPlanPrices() {
    for entry in FaqEntries.all {
      for text in [entry.question, entry.answer] {
        let unapproved = Set(dollarAmounts(in: text)).subtracting(Self.approvedPrices)
        XCTAssertTrue(unapproved.isEmpty, "FAQ '\(entry.id)' quotes \(unapproved): \(text)")
      }
    }
  }

  // Same rule, scoped to the billing surfaces: the Plan screen's founding text and footer, and Terms section 22.
  // Other Terms sections (e.g. the liability cap) legitimately quote other amounts.
  func test_planScreenAndTermsBillingQuoteOnlyTheApprovedPlanPrices() {
    let texts = [
      PlanView.footerCopy(for: .parent), PlanView.footerCopy(for: .player), PlanView.foundingCopy,
      TermsOfServiceContent.subscriptionsHeading
    ]
      + TermsOfServiceContent.subscriptionClauses
    for text in texts {
      let unapproved = Set(dollarAmounts(in: text)).subtracting(Self.approvedPrices)
      XCTAssertTrue(unapproved.isEmpty, "quotes \(unapproved): \(text)")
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

  // Web faqEntries.ts `cost` (web#2213) byte for byte. Prices are allowed under App Review 3.1.1 (Chris, 2026-12-15).
  func test_costEntryDescribesPerPlayerPricingAndFoundingClose() {
    let cost = FaqEntries.all.first { $0.id == "cost" }
    XCTAssertEqual(
      cost?.answer,
      "It's free right now. Every family that signs up by January 31, 2027 keeps full access free for "
        + "life — no card, no catch. Sibling families added to a founding family by January 31, 2027 are free for "
        + "life too. After the founding window closes, new families get a 30-day free trial, then pricing is per "
        + "player: $99/year or $12.99/month for one player, and $147.99/year or $19.49/month for two players. "
        + "These are US prices. For three or more players, email support@therecruitingcompass.com."
    )
  }

  func test_costEntryDropsRetiredSiblingPricingAndNeverMentionsTheWebsite() {
    let answer = FaqEntries.all.first { $0.id == "cost" }?.answer ?? ""
    XCTAssertFalse(answer.contains("each sibling's family costs less"))
    XCTAssertFalse(answer.contains("each player's family has its own plan"))
    for phrase in ["website", "stripe", "link.com", "checkout"] {
      XCTAssertFalse(answer.localizedCaseInsensitiveContains(phrase), phrase)
    }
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
