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
    "parent-before-athlete",
    "family-required",
    "privacy",
    "too-early",
    "different",
    "why-no-athletic-fit",
    "template-hidden",
    "why-no-reply",
    "task-locked",
    "share-document",
    "analytics-opt-out"
  ]

  func test_matchesCanonicalFaqIdsAndOrder() {
    XCTAssertEqual(FaqEntries.all.map(\.id), canonicalIds)
  }

  // Web's `family` answer (web#1398), except where the switcher is: web's header, iOS's Home (#892).
  func test_familyEntryMatchesCanonicalCopy() {
    let family = FaqEntries.all.first { $0.id == "family" }
    XCTAssertEqual(
      family?.answer,
      "Yes. Parents and athletes join one family account — by email invite or Family Code — and see the same "
        + "schools, coaches, interactions, and timeline. Each family is built around one athlete; a parent with more "
        + "than one athlete joins each athlete's family and taps Switch on Home to move between them."
    )
  }

  // Web faqEntries.ts `cost` (web#2465) byte for byte. Prices are allowed under App Review 3.1.1 (Chris, 2026-12-15).
  func test_costEntryDescribesPerAthletePricingAndFoundingClose() {
    let cost = FaqEntries.all.first { $0.id == "cost" }
    XCTAssertEqual(
      cost?.answer,
      "It's free right now. Every family that signs up by January 31, 2027 keeps full access free for "
        + "life, for as long as the family account stays active and we offer the service. No card required. "
        + "A parent who joined by that date and is still in a founding family can add another athlete's family "
        + "later, and it's free on the same terms. "
        + "After the founding window closes, new families get a 30-day free trial, then pricing is per "
        + "athlete: $99/year or $12.99/month for one athlete, and $147.99/year or $19.49/month for two athletes. "
        + "These are US prices. For three or more athletes, email support@therecruitingcompass.com."
    )
  }

  func test_costEntryDropsRetiredSiblingPricingAndNeverMentionsTheWebsite() {
    let answer = FaqEntries.all.first { $0.id == "cost" }?.answer ?? ""
    XCTAssertFalse(answer.contains("each sibling's family costs less"))
    XCTAssertFalse(answer.contains("each athlete's family has its own plan"))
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

  // Web faqEntries.ts `parent-before-athlete` byte for byte (ios#815).
  func test_parentBeforeAthleteEntryMatchesCanonicalCopy() {
    let entry = FaqEntries.all.first { $0.id == "parent-before-athlete" }
    XCTAssertEqual(entry?.category, "family")
    XCTAssertEqual(entry?.question, "I signed up before my athlete. What do I see?")
    XCTAssertEqual(
      entry?.answer,
      "Home shows what you can do now: add schools, coaches, camps and showcases, and invite your "
        + "athlete. It also shows the steps for their grade, which are read-only for you. Once your athlete joins, "
        + "they see everything you added, and anything they enter themselves replaces the details you gave."
    )
  }

  // Web `analytics-opt-out` (ios#815), with the location sentence changed to where iOS puts the toggle
  // (More → Settings → Privacy) and the "from the app version that adds it" caveat dropped: this app has it.
  func test_analyticsOptOutEntryPointsToTheIosToggle() {
    let entry = FaqEntries.all.first { $0.id == "analytics-opt-out" }
    XCTAssertEqual(entry?.category, "account")
    XCTAssertEqual(entry?.question, "Can I turn off analytics?")
    XCTAssertEqual(
      entry?.answer,
      "Yes. Turn off Share usage analytics in Settings → Privacy. We stop collecting how you use the app, and it "
        + "was never used for advertising. Error reports still reach us so we can fix problems. It starts off "
        + "for athletes under 18. The setting follows your account."
    )
    XCTAssertFalse(entry?.answer.contains("My Profile") ?? true)
    XCTAssertFalse(entry?.answer.contains("TRC") ?? true)
  }

  func test_newEntriesNeverMentionTheWebsiteOrCheckout() {
    for id in ["parent-before-athlete", "analytics-opt-out"] {
      let text = FaqEntries.all.first { $0.id == id }.map { $0.question + " " + $0.answer } ?? ""
      XCTAssertFalse(text.isEmpty, id)
      for phrase in ["website", "stripe", "checkout", "subscribe", "http"] {
        XCTAssertFalse(text.localizedCaseInsensitiveContains(phrase), "\(id): \(phrase)")
      }
    }
  }

  /// Word for word with web `components/Help/faqEntries.ts`.
  func test_whyNoReplyEntryMatchesWeb() {
    let entry = FaqEntries.all.first { $0.id == "why-no-reply" }
    XCTAssertEqual(entry?.category, "coaches")
    XCTAssertEqual(entry?.question, "Why hasn't this coach replied?")
    XCTAssertEqual(
      entry?.answer,
      "There can be many reasons, and we can't tell which one applies. Contact rules may be one: in Division I, "
        + "the NCAA sets the first date coaches can write back, based on your grade and sport, and nobody can reply "
        + "during a recruiting shutdown. Check the school's page to see what coaches can do right now. A polite "
        + "follow-up with something new, like your schedule or a recent result, is always OK.")
  }

  func test_calendarsAnswerMatchesWeb() {
    XCTAssertEqual(
      FaqEntries.all.first { $0.id == "calendars" }?.answer,
      "Each school's page shows what coaches there can do right now, based on the official 2026-27 NCAA calendars "
        + "for Division I and II. Division III and the NAIA have no recruiting calendar, but contact rules still apply. "
        + "We don't have calendar information for junior colleges. Always confirm dates with the NCAA or the school "
        + "before acting on them.")
  }
}
