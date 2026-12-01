import Foundation

/// Terms of Service sections 16 and 22, ported from the web `pages/legal/terms.vue`. `TermsOfServiceContentTests`
/// guards against the Fit Score and website-billing wording returning.
enum TermsOfServiceContent {
  static let fitSignalsHeading = "16. Fit Signals Disclaimer"

  static let fitSignalsClauses = [
    "The Recruiting Compass shows fit signals to help athletes gauge potential compatibility with schools: " +
        "a personal fit rating based on location, campus size, and cost preferences, and an academic comparison " +
        "of the athlete's SAT or ACT scores with a school's published ranges. Fit signals are based on user-entered " +
        "data and publicly available school information. They do not assess athletic ability or roster opportunity.",
    "Fit signals are not an official assessment, guarantee of admission, scholarship offer, or endorsement by any " +
        "institution or athletic program. They are a general gauge only and should be used as one of many tools " +
        "in the recruiting process — not as the sole basis for any decision.",
    "Note: The relationship between fit signals and NCAA recruiting rules is subject to attorney review."
  ]

  static let subscriptionsHeading = "22. Subscriptions and Payments"

  static let subscriptionClauses = [
    "(a) Free access. The Service is currently offered at no charge. Families who create an account before we begin charging " +
        "(\"Founding Families\") keep full access at no charge for as long as their family account remains active.",
    "(b) Paid plans. We may introduce paid subscription plans. Where offered, a subscription is billed per player's " +
        "family, and each sibling's family has its own subscription. A subscription renews automatically at the end of each " +
        "billing period until cancelled. Prices are shown before you subscribe.",
    "(c) Billing and cancellation. Subscriptions are purchased through the Apple App Store and are billed and managed by " +
        "Apple; cancel through your Apple ID subscription settings. Cancellation takes effect at the end of the current " +
        "billing period.",
    "(d) Refunds. Refunds for App Store purchases are governed by Apple's policies.",
    "(e) Free trials and read-only access. We may offer a free trial. When a trial or subscription ends, your family account " +
        "becomes read-only: you can view and export your data but cannot add or change it, and your public athlete profile is not " +
        "available until a subscription is active.",
    "(f) Price changes. We will give existing subscribers at least 30 days' notice before a price change takes effect.",
    "(g) Your data. We do not delete your data when a subscription lapses. Section 14 continues to apply."
  ]
}
