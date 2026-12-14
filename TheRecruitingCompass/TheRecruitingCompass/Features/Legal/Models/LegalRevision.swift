import Foundation

/// Single source of truth for the legal documents' "Last Updated" date, shared by both
/// Terms of Service and Privacy Policy. Mirrors the web app's `CURRENT_TERMS_VERSION`
/// (utils/legal.ts) and the "Last Updated" date shown on the web legal pages. Bump all
/// three in lockstep whenever the legal documents materially change.
enum LegalRevision {
  /// December 11, 2026 — current Privacy Policy revision (analytics wording, minors defaults, analytics opt-out,
  /// Stripe named; ios#785). Dec 10 added Address Suggestions / Nominatim (web#2115). Dec 6 added the public
  /// profile, visitor data, height and weight (web#2042).
  static let lastUpdated: Date = makeDate(year: 2026, month: 12, day: 11)

  /// December 14, 2026 — Terms §22(c) says plans cover one or two players (web#2209); the web line about emailing
  /// support for three or more players is omitted here (App Review 3.1.1). Dec 8: §22 mirrors the web
  /// website-checkout wording (web#2068, web#2072, web#2089). Dec 6 matched §22 to the subscription
  /// tiers (web#2042). Dec 1 renamed §16 to
  /// the Fit Signals Disclaimer (web#1950); Oct 19 removed website-billing language (restore with web billing, web#617).
  /// Mirrors web `CURRENT_TERMS_VERSION` (utils/legal.ts) and pages/legal/terms.vue "Last Updated". Bump in lockstep.
  static let termsLastUpdated: Date = makeDate(year: 2026, month: 12, day: 14)

  private static func makeDate(year: Int, month: Int, day: Int) -> Date {
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    return Calendar(identifier: .gregorian).date(from: components) ?? .now
  }
}
