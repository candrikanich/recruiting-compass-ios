import Foundation

/// Single source of truth for the legal documents' "Last Updated" date, shared by both
/// Terms of Service and Privacy Policy. Mirrors the web app's `CURRENT_TERMS_VERSION`
/// (utils/legal.ts) and the "Last Updated" date shown on the web legal pages. Bump all
/// three in lockstep whenever the legal documents materially change.
enum LegalRevision {
  /// January 1, 2027 — §7 says how long profile visits, contact form details, help feedback and audit logs are
  /// kept (web#2484), and that a deleted account's data is gone within 31 days (web#2787).
  /// Dec 23: says "athlete" instead of "player" throughout; no rule changed.
  /// Dec 20: "Other Emails We Send" says each non-transactional email has an unsubscribe link (web#2268).
  /// Dec 15: unpublish and deletion wording, "Other Emails We Send",
  /// RevenueCat subscription status and Apple payment entries (web#2211, web#2213, ios#811). Dec 11 changed the
  /// analytics wording, minors defaults, analytics opt-out and named Stripe (ios#785). Dec 10 added Address
  /// Suggestions / Nominatim (web#2115). Dec 6 added the public profile, visitor data, height and weight (web#2042).
  static let lastUpdated: Date = makeDate(year: 2027, month: 1, day: 1)

  /// January 1, 2027 — §13 says a deleted account's data is gone within 31 days (web#2787).
  /// Dec 29: §11 names each way a parent agrees to the Terms for a minor (web#2600).
  /// Dec 23: says "athlete" instead of "player" throughout; §22(g) says you can still mark tasks complete on a read-only account (web#1234).
  /// Dec 20: §17 says each non-transactional email has an unsubscribe link (web#2268).
  /// Dec 16: §22(g) says the public athlete profile is hidden while the subscription is inactive and
  /// can be unpublished at any time (web#2214, ios#821). Dec 15: Terms round 2 (web#2209, web#2211, web#2213, ios#811): the exact US plan prices in §22(c),
  /// "Additional Terms for the iOS App" as §23 and contact at §24. Web's website-purchase wording stays omitted
  /// (App Review 3.1.1). Dec 14: §22(c) said plans cover one or two players (web#2209). Dec 8: §22 mirrors the web
  /// website-checkout wording (web#2068, web#2072, web#2089). Dec 6 matched §22 to the subscription
  /// tiers (web#2042). Dec 1 renamed §16 to
  /// the Fit Signals Disclaimer (web#1950); Oct 19 removed website-billing language (restore with web billing, web#617).
  /// Mirrors web `CURRENT_TERMS_VERSION` (utils/legal.ts) and pages/legal/terms.vue "Last Updated". Bump in lockstep.
  static let termsLastUpdated: Date = makeDate(year: 2027, month: 1, day: 1)

  private static func makeDate(year: Int, month: Int, day: Int) -> Date {
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    return Calendar(identifier: .gregorian).date(from: components) ?? .now
  }
}
