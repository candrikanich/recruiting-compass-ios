import Foundation

/// Single source of truth for the legal documents' "Last Updated" date, shared by both
/// Terms of Service and Privacy Policy. Mirrors the web app's `CURRENT_TERMS_VERSION`
/// (utils/legal.ts) and the "Last Updated" date shown on the web legal pages. Bump all
/// three in lockstep whenever the legal documents materially change.
enum LegalRevision {
  /// December 1, 2026 — current Privacy Policy revision (fit signals replace the Fit Score, web#1950).
  static let lastUpdated: Date = makeDate(year: 2026, month: 12, day: 1)

  /// December 1, 2026 — Terms revision that renamed §16 to the Fit Signals Disclaimer (web#1950). Oct 26 made §22
  /// billing per player (web#1510); Oct 19 removed website-billing language (restore with web billing, web#617).
  /// Mirrors web `CURRENT_TERMS_VERSION` (utils/legal.ts) and pages/legal/terms.vue "Last Updated". Bump in lockstep.
  static let termsLastUpdated: Date = makeDate(year: 2026, month: 12, day: 1)

  private static func makeDate(year: Int, month: Int, day: Int) -> Date {
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    return Calendar(identifier: .gregorian).date(from: components) ?? .now
  }
}
