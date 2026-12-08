import Foundation

/// Terms of Service sections 16 and 22, ported from the web `pages/legal/terms.vue`. `TermsOfServiceContentTests`
/// guards against the Fit Score wording returning and pins the website-billing wording to the approved sentences.
enum TermsOfServiceContent {
  static let fitSignalsHeading = "16. Fit Signals Disclaimer"

  static let fitSignalsClauses = [
    "The Recruiting Compass shows fit signals to help athletes gauge potential compatibility with schools: " +
        "a personal fit rating based on location, campus size, and cost preferences, and an academic comparison " +
        "of the athlete's SAT or ACT scores with a school's published ranges. Fit signals are based on user-entered " +
        "data and publicly available school information. They do not assess athletic ability or roster opportunity.",
    "Fit signals are not an official assessment, guarantee of admission, scholarship offer, or endorsement by any " +
        "institution or athletic program. They are a general gauge only and should be used as one of many tools " +
        "in the recruiting process — not as the sole basis for any decision."
  ]

  static let subscriptionsHeading = "22. Subscriptions and Payments"

  static let subscriptionClauses = [
    "(a) Founding Families. A family account created on or before January 31, 2027 (Eastern Time) is a \"Founding " +
        "Family.\" A Founding Family keeps full access at no charge for as long as the family account stays active and we " +
        "offer the Service. A family account that is deleted and created again after January 31, 2027 is not a Founding Family.",
    "(b) Who can subscribe. Only a parent or guardian who is 18 or older can buy a subscription. Athletes cannot buy one.",
    "(c) Plans and prices. A subscription is priced by the number of players it covers, and each " +
        "added player costs less than the first. As a guide, one player costs $99/year or $12.99/month, " +
        "and each added player adds $49/year or $6.50/month, rounded to the nearest App Store price. The " +
        "top plan covers 4 or more players. If one of your players is already covered as a Founding " +
        "Family, you pay only the added-player price for the others. The plan, price, and billing period " +
        "are shown before you confirm, and that is the price you pay.",
    "(d) Automatic renewal. A subscription renews automatically at the end of each billing period, at the price then in " +
        "effect, until you cancel it.",
    "(e) Billing and cancellation. Subscriptions bought in the Apple App Store are billed and managed " +
        "by Apple. Payment is charged to your Apple ID when you confirm the purchase, and you cancel " +
        "through your Apple ID subscription settings. For an App Store subscription, cancellation takes " +
        "effect at the end of the current billing period. To avoid being charged for the next period, " +
        "cancel at least 24 hours before the current period ends.",
    "If you subscribe on our website, the purchase is processed by our payment processor, Stripe, and " +
        "you are charged when you confirm the purchase. You can cancel a website subscription at any time " +
        "from the Plan page of your account.",
    "(f) Refunds. Refunds for App Store purchases are governed by Apple's policies, and you request " +
        "them from Apple. We handle refunds for purchases made on our website. We do not give prorated " +
        "refunds for a partial billing period unless the law requires one. Cancelling stops your next " +
        "renewal; it does not refund a period you have already paid for.",
    "(g) Free trials and read-only access. A family account created after January 31, 2027 starts with a free trial of at " +
        "least 30 days. A trial needs no payment details and does not turn into a paid subscription by itself. When a trial " +
        "or subscription ends, your family account becomes read-only: you can view and export your data but cannot add or " +
        "change it, and your public athlete profile is not available until a subscription is active.",
    "(h) Price changes. Whether you subscribe through our website or the App Store, we will give " +
        "existing subscribers at least 30 days' notice before a price change takes effect. Apple may also " +
        "ask you to agree to a price increase before it applies to an App Store subscription.",
    "(i) Your data. We do not delete your data when a subscription lapses. Section 14 continues to apply."
  ]
}
