import Foundation

/// Terms of Service text that has a drift guard, ported from the web `pages/legal/terms.vue` (Terms revision
/// 2026-12-15). `TermsOfServiceContentTests` pins every string here.
///
/// Intentional deviation from web (App Review 3.1.1, ios#770 / ios#782 / ios#811): the in-app Terms name Apple as the
/// only seller. Web's website-purchase wording is omitted on purpose: Stripe, Link, Stripe Managed Payments, the
/// "LINK.COM*" statement descriptor, the website paragraph of §22(e), the website halves of §22(f), (h) and (j), and
/// the 30-day website price notice. Never mention buying outside the App Store here, and never name Stripe or Link as
/// a payment party. The plan prices themselves are allowed (Chris, 2026-12-15).
enum TermsOfServiceContent {
  private static let supportEmail = "support@therecruitingcompass.com"

  // MARK: - Preamble and sections 1, 3, 4, 7

  static let privacyPreamble =
    "Please also review our Privacy Policy, which is incorporated by reference into these Terms."

  static let agreementClauses = [
    "By accessing and using The Recruiting Compass website, iOS app, and related services (the \"Service\"), " +
      "you agree to be bound by these Terms and Conditions. If you do not agree to abide by the above, please do " +
      "not use this service.",
    "If you are under 18 years of age, you may use the Service only with the involvement, supervision, and " +
      "consent of a parent or legal guardian who agrees to these Terms on your behalf and accepts responsibility " +
      "for your use of the Service. By creating or approving an account for a minor, the parent or guardian " +
      "represents that they have the legal authority to enter into these Terms on the minor's behalf. See " +
      "Section 11 for details."
  ]

  static let disclaimerClauses = [
    "The materials on The Recruiting Compass are provided on an \"as is\" basis. The Recruiting Compass makes no " +
      "warranties, expressed or implied, and hereby disclaims and negates all other warranties including, " +
      "without limitation, implied warranties or conditions of merchantability, fitness for a particular " +
      "purpose, or non-infringement of intellectual property or other violation of rights.",
    "Some states do not allow limits on implied warranties, so some of these limits may not apply to you."
  ]

  static let limitationsClauses = [
    "To the fullest extent permitted by applicable law, in no event shall The Recruiting Compass or its " +
      "suppliers be liable for any indirect, incidental, special, consequential, or punitive damages " +
      "(including, without limitation, damages for loss of data or profit, or due to business interruption) " +
      "arising out of the use or inability to use the Service, even if The Recruiting Compass has been notified " +
      "of the possibility of such damage.",
    "In all cases, The Recruiting Compass's total liability to you for any claim arising from or relating to " +
      "these Terms or the Service shall not exceed the greater of (a) $100.00 USD or (b) the total amount you " +
      "paid to The Recruiting Compass in the twelve (12) months preceding the claim.",
    "Some states do not allow limits on certain damages or liability, so some of these limits may not apply to you."
  ]

  static let modificationsClauses = [
    "The Recruiting Compass may revise these Terms at any time. For material changes — including changes to " +
      "pricing, data practices, arbitration terms, or core Service features — we will provide at least 14 days' " +
      "advance notice via an in-app notification and, where feasible, email. Your continued use of the Service " +
      "after the effective date of any change constitutes your acceptance of the updated Terms.",
    "For minor, non-material changes (such as clarifications or formatting updates), the updated Terms are " +
      "effective immediately upon posting.",
    "For price changes, the notice terms in Section 22(h) control over this section."
  ]

  // MARK: - Section 11

  static let minorsClause =
    "Athletes aged 13 to 17 may use the Service only with the consent and supervision of a parent or legal guardian. " +
    "A parent or guardian must agree to these Terms on the minor's behalf by confirming the minor's account, " +
    "either through the link we email them or in the app, or by inviting the minor to their family from an " +
    "account with a verified email address. The parent or guardian is the responsible party for the minor's " +
    "account and use of the Service, and any agreement to arbitration or other provisions in these Terms is " +
    "entered into by that parent or guardian on the minor's behalf."

  // MARK: - Section 12

  static let arbitrationClauses = [
    "Informal resolution first. Before starting an arbitration, you and The Recruiting Compass agree to try to " +
      "resolve any dispute informally. You agree to send a written description of the dispute to " +
      "\(supportEmail), and both parties will negotiate in good faith for at least 60 days before either may " +
      "commence arbitration.",
    "Any dispute, claim, or controversy arising out of or relating to these Terms or the Service that is not " +
      "resolved informally shall be resolved by binding arbitration administered by the American Arbitration " +
      "Association (AAA) under its Consumer Arbitration Rules, rather than in court.",
    "Delegation. The arbitrator has the exclusive authority to resolve any dispute about the interpretation, " +
      "applicability, enforceability, or formation of this arbitration agreement, including whether a claim is " +
      "subject to arbitration — except that a court decides the enforceability of the class-action waiver below.",
    "Arbitration fees. For claims subject to the AAA Consumer Arbitration Rules, The Recruiting Compass will pay " +
      "the AAA filing, administrative, and arbitrator fees to the extent those Rules require, and otherwise as " +
      "required by applicable law.",
    "Mass filings. If 25 or more similar claims are asserted against The Recruiting Compass by or with the " +
      "assistance of the same or coordinated counsel, the claims will be administered in staged batches of no " +
      "more than 50 (with representative \"bellwether\" proceedings first), and any applicable statutes of " +
      "limitations will be tolled for claims awaiting their batch.",
    "Jury-trial waiver & venue. You and The Recruiting Compass each waive the right to a trial by jury. Any " +
      "in-person arbitration hearing, and any action permitted to proceed in court, will take place in Cuyahoga " +
      "County, Ohio, unless applicable law or the AAA Rules require otherwise.",
    "Class Action Waiver: You waive your right to participate in any class action lawsuit or class-wide " +
      "arbitration. All claims must be brought in your individual capacity, not as a plaintiff or class member " +
      "in any purported class or representative proceeding.",
    "Severability of this waiver. If the class-action waiver above is found unenforceable as to a particular " +
      "claim, then that claim (and only that claim) will be severed from arbitration and brought in a court of " +
      "competent jurisdiction; the remainder of this arbitration agreement will continue to apply.",
    "This arbitration provision does not apply to claims that qualify for small claims court. This arbitration " +
      "provision is governed by the Federal Arbitration Act.",
    "Your right to opt out: You may opt out of this arbitration agreement and class-action waiver by sending " +
      "written notice to \(supportEmail) within 30 days of first accepting these Terms. Your notice must include " +
      "your name and the email address associated with your account. Opting out will not affect any other part " +
      "of these Terms.",
    "Minors: A parent or guardian may opt a minor out of this arbitration agreement and class-action waiver in " +
      "the same way, on the minor's behalf, within 30 days of first accepting these Terms for the minor.",
    "Court for intellectual property. Either party may ask a court for an injunction to stop misuse of its " +
      "intellectual property, without first going through informal resolution or arbitration."
  ]

  // MARK: - Sections 13, 14, 17, 18

  static let terminationClauses = [
    "The Recruiting Compass reserves the right to suspend or terminate your account and access to the Service at " +
      "any time, with or without notice, for conduct that we believe violates these Terms or is harmful to other " +
      "users, The Recruiting Compass, or third parties, or for any other reason at our sole discretion.",
    "Upon termination, your right to use the Service will immediately cease. Your data will be handled in " +
      "accordance with our Privacy Policy retention schedule. You may also delete your own account at any time " +
      "through your account settings.",
    "If you delete your account, we delete your personal data within 31 days of your request. You can cancel " +
      "the deletion during the first 30 days. Information you added for a family that still has other members stays " +
      "with that family. Deleting your account does not cancel an App Store subscription. Cancel it in your " +
      "Apple ID settings first."
  ]

  static let userContentClauses = [
    "You retain ownership of all data and content you enter into the Service, including schools, coaches, " +
      "interaction notes, and academic information (\"User Content\"). By using the Service, you grant The " +
      "Recruiting Compass a limited, non-exclusive license to store, display, and process your User Content " +
      "solely to provide and improve the Service.",
    "Public athlete profile. If your family publishes an athlete profile, anyone who has its link can see it, " +
      "without an account. Publish only what you are comfortable sharing. A parent or the athlete can unpublish " +
      "the profile in the app while your family account can make changes. Deleting the athlete's account also " +
      "takes it down.",
    "Contact form. A coach or other visitor can send a message through the contact form on a public athlete " +
      "profile. We receive and store that message, and pass it to the athlete's family through the Service.",
    "School, program, and institutional data sourced from the U.S. Department of Education College Scorecard " +
      "API or other third-party sources is provided by The Recruiting Compass as a reference resource. You may " +
      "not export, redistribute, or commercially exploit this third-party data.",
    "The Recruiting Compass may use aggregated, anonymized, non-personally identifiable data derived from " +
      "Service usage for product improvement, analytics, and research."
  ]

  static let emailClauses = [
    "By creating an account, you agree to receive transactional emails necessary to operate the Service, " +
      "including account confirmations, password resets, and family invitation notifications. These " +
      "transactional emails cannot be opted out of while your account is active.",
    "We send promotional emails, such as product updates, recruiting tips, and information about paid features, " +
      "only to adults who opt in. We do not send them to anyone under 18. You can turn them on or off in your " +
      "account settings, or use the unsubscribe link in any such email.",
    "Reminders and digests are non-transactional emails. They include follow-up reminders, event alerts, " +
      "deadline alerts, and the weekly digest. They are on until you turn them off. Each non-transactional " +
      "email has an unsubscribe link. You can also turn them off with their switches under Settings → " +
      "Notifications, which stops both the app notification and the email."
  ]

  static let indemnificationClauses = [
    "You agree to indemnify, defend, and hold harmless The Recruiting Compass and its officers, directors, " +
      "employees, contractors, and agents from and against any and all claims, liabilities, damages, losses, " +
      "and expenses (including reasonable attorneys' fees) arising out of: (a) your breach of these Terms; (b) " +
      "your misuse of the Service; or (c) your infringement of any intellectual property or other rights of any " +
      "third party through your use of the Service."
  ]

  // MARK: - Section 16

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

  // MARK: - Section 22

  static let subscriptionsHeading = "22. Subscriptions and Payments"

  /// §22(a) through (e), rendered before the payment list.
  static let subscriptionBillingClauses = [
    "(a) Founding Families. A family account created on or before January 31, 2027 (Eastern Time) is a " +
      "\"Founding Family.\" A family account created later also becomes a Founding Family when a parent or " +
      "guardian joins it who, at that time, is a parent or guardian in a Founding Family they joined on or " +
      "before that date. A Founding Family keeps full access at no charge for as long as the family account " +
      "stays active and we offer the Service. A family account that is deleted and created again after " +
      "January 31, 2027 is not a Founding Family.",
    "(b) Who can subscribe. Only a parent or guardian who is 18 or older can buy a subscription. Athletes cannot " +
      "buy one.",
    "(c) Plans and prices. A subscription is priced by the number of athletes it covers. One athlete costs " +
      "$99/year or $12.99/month. Two athletes cost $147.99/year or $19.49/month. These are US prices. For three " +
      "or more athletes, email \(supportEmail) and we will work out a plan with you. A Founding Family, as " +
      "described in (a), stays free, including any athletes added to it. The plan, price, and billing period " +
      "are shown before you confirm, and that is the price you pay.",
    "(d) Automatic renewal. A subscription renews automatically at the end of each billing period, at the price " +
      "then in effect, until you cancel it.",
    "(e) Billing and cancellation. Subscriptions bought in the Apple App Store are billed and managed by Apple. " +
      "Payment is charged to your Apple ID when you confirm the purchase, and you cancel through your Apple ID " +
      "subscription settings. For an App Store subscription, cancellation takes effect at the end of the " +
      "current billing period. To avoid being charged for the next period, cancel at least 24 hours before the " +
      "current period ends."
  ]

  static let paymentPartiesIntro = "Who handles your payment."

  static let paymentParties = [
    "iOS app: Apple is the seller and billing party. Your Apple ID is charged, and you manage, cancel, and ask " +
      "for refunds through Apple.",
    "Subscription status: RevenueCat manages your subscription status. It receives purchase and subscription " +
      "information, never your card number."
  ]

  /// §22(f) through (j), rendered after the payment list.
  static let subscriptionTermsClauses = [
    "(f) Refunds. Refunds for App Store purchases are governed by Apple's policies, and you request them from " +
      "Apple. We do not give prorated refunds for a partial billing period unless the law requires one. " +
      "Cancelling stops your next renewal; it does not refund a period you have already paid for.",
    "(g) Free trials and read-only access. A family account created after January 31, 2027 starts with a free " +
      "trial of at least 30 days. A trial needs no payment details and does not turn into a paid subscription " +
      "by itself. When a trial or subscription ends, your family account becomes read-only: you can view and " +
      "export your data and mark tasks complete, but you cannot add or change your other recruiting " +
      "information. Your public athlete profile is hidden while your subscription is inactive and returns " +
      "when you renew. You can unpublish it at any time.",
    "(h) Price changes. We will give existing subscribers notice of a price change as required by law and, for " +
      "App Store subscriptions, by Apple's rules.",
    "(i) Your data. When a subscription lapses, your data stays. You can still view it, export it, or delete " +
      "your account. Section 14 continues to apply.",
    "(j) Closing your account. If we close your account without cause, App Store refunds go through Apple."
  ]

  /// §22 (a) through (j) in order.
  static var subscriptionClauses: [String] { subscriptionBillingClauses + subscriptionTermsClauses }

  // MARK: - Sections 23 and 24

  static let iosHeading = "23. Additional Terms for the iOS App"

  static let iosIntro = "These terms apply only if you use the iOS app."

  /// The Apple minimum terms for the EULA, one bullet each.
  static let iosTerms = [
    "Who the agreement is with: These Terms are between you and The Recruiting Compass LLC, not Apple. We are " +
      "solely responsible for the iOS app and its content.",
    "License: Your license to use the iOS app cannot be transferred. You may use it only on Apple-branded " +
      "products that you own or control, as the App Store Usage Rules allow.",
    "Support: We are responsible for support and maintenance of the iOS app. Apple has no duty to provide either.",
    "Warranty: If the iOS app does not meet a warranty that applies, you may tell Apple, and Apple will refund " +
      "the purchase price of the app, if any. Apple has no other warranty duty for the iOS app.",
    "Claims: We, not Apple, are responsible for claims about the iOS app, such as product liability, legal or " +
      "regulatory compliance, and consumer protection. We, not Apple, are also responsible for investigating " +
      "and defending a third-party claim that the iOS app infringes intellectual property.",
    "Export and sanctions: By using the iOS app, you confirm that you are not in a country the U.S. government " +
      "has embargoed or designated as a \"terrorist supporting\" country, and that you are not on any U.S. " +
      "government list of prohibited or restricted parties.",
    "Contact: Questions, complaints, or claims about the iOS app go to The Recruiting Compass LLC, " +
      "34125 Center Ridge Rd #1012, North Ridgeville, OH 44039, or \(supportEmail).",
    "Other agreements: When you use the iOS app, you must also follow any other agreements that apply to you, " +
      "such as your wireless data service agreement.",
    "Apple as a third party: Apple and its subsidiaries are third-party beneficiaries of these Terms as they " +
      "apply to the iOS app. Once you accept these Terms, Apple may enforce them against you."
  ]

  static let contactHeading = "24. Contact Information"

  /// Every string in this file, for drift guards that scan the whole in-app Terms.
  static var allText: String {
    let groups: [[String]] = [
      [privacyPreamble],
      agreementClauses, disclaimerClauses, limitationsClauses, modificationsClauses, [minorsClause],
      arbitrationClauses,
      terminationClauses, userContentClauses, emailClauses, indemnificationClauses, fitSignalsClauses,
      subscriptionClauses, [paymentPartiesIntro], paymentParties, [iosHeading, iosIntro], iosTerms,
      [fitSignalsHeading, subscriptionsHeading, contactHeading]
    ]
    return groups.flatMap { $0 }.joined(separator: "\n")
  }
}
