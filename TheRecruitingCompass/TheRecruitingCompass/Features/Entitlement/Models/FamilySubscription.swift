import Foundation

enum SubscriptionStatus: String, Codable, Sendable {
  case founding, trialing, active, comp
  case readOnly = "read_only"
  /// Decode-only fallback for statuses this build does not know. Never written back.
  case unknown

  init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = SubscriptionStatus(rawValue: raw) ?? .unknown
  }
}

enum PlanLabel {
  static let unavailable = String(localized: "Plan unavailable")
  static let noFamily = String(localized: "Finish setting up your family to see your plan")
}

/// Trial countdown wording and thresholds. Mirrors web `domain/billing/trialLifecycle.ts`.
enum TrialCopy {
  static let timeZone = TimeZone(identifier: "America/New_York") ?? .current
  static let bannerDays = 7

  static func daysLeftPhrase(_ days: Int) -> String {
    switch days {
    case ...0: String(localized: "ends today")
    case 1: String(localized: "1 day left")
    default: String(localized: "\(days) days left")
    }
  }

  static let afterTrialCopy =
    "After that, you can still see everything you've added, but editing pauses until you choose a plan."
  static let seePlanLink = String(localized: "See your plan")

  /// "today", "tomorrow, Friday, September 4" or "Tuesday, September 8": Eastern, like the web Plan page.
  static func endsOnPhrase(endsAt: Date, daysLeft days: Int) -> String {
    let date = endsAt.formatted(
      Date.FormatStyle(timeZone: timeZone).weekday(.wide).month(.wide).day()
        .locale(Locale(identifier: "en_US"))
    )
    switch days {
    case ...0: return String(localized: "today")
    case 1: return String(localized: "tomorrow, \(date)")
    default: return date
    }
  }

  static func bannerMessage(daysLeft days: Int) -> String {
    switch days {
    case ...0: String(localized: "Your free trial ends today.")
    case 1: String(localized: "Your free trial ends tomorrow.")
    default: String(localized: "Your free trial ends in \(days) days.")
    }
  }
}

struct FamilySubscription: Codable, Sendable, Equatable {
  let familyUnitId: String
  let status: SubscriptionStatus
  let source: String
  let trialEndsAt: Date?
  let currentPeriodEnd: Date?

  enum CodingKeys: String, CodingKey {
    case familyUnitId = "family_unit_id"
    case status, source
    case trialEndsAt = "trial_ends_at"
    case currentPeriodEnd = "current_period_end"
  }

  /// Mirrors SQL `family_can_write`, or nil while unknown. Whether a trial is still running is the server's answer,
  /// never this device's clock: a wrong clock would block a family the server lets write (#931).
  func canWrite(trialRunning: Bool?) -> Bool? {
    switch status {
    case .founding, .active, .comp:
      return true
    case .trialing:
      return trialRunning
    case .readOnly, .unknown:
      return false
    }
  }

  /// Eastern calendar days left (0 = ends today), the calendar the web emails and banner use. Nil when not
  /// trialing, when `trial_ends_at` is missing (never guessed from the device clock), or once it has passed.
  func trialDaysLeft(now: Date = .now) -> Int? {
    guard status == .trialing, let trialEndsAt, trialEndsAt > now else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TrialCopy.timeZone
    let start = calendar.startOfDay(for: now)
    let end = calendar.startOfDay(for: trialEndsAt)
    return calendar.dateComponents([.day], from: start, to: end).day
  }

  /// "Your free trial ends {date}." for the Plan screen, gated exactly like the banner's day count: nil unless
  /// trialing with a known, future end date and trials not held. Never carries a price (App Review 3.1.1).
  func trialEndsMessage(now: Date = .now, countdownVisible: Bool) -> String? {
    guard countdownVisible, let trialEndsAt, let days = trialDaysLeft(now: now) else { return nil }
    return String(localized: "Your free trial ends \(TrialCopy.endsOnPhrase(endsAt: trialEndsAt, daysLeft: days)).")
  }

  /// Days for the slim banner, or nil to keep it hidden: outside the last 7 days, trials held, or not trialing.
  func trialBannerDays(now: Date = .now, countdownVisible: Bool) -> Int? {
    guard countdownVisible, let days = trialDaysLeft(now: now), days <= TrialCopy.bannerDays else { return nil }
    return days
  }

  /// Only a parent can buy (Chris, 2026-11-24), so an athlete, or a missing role, never reads a prompt to
  /// subscribe or a renewal date they cannot act on.
  func planLabel(role: UserRole?, now: Date = .now, countdownVisible: Bool = true, trialRunning: Bool? = nil) -> String {
    let isParent = role == .parent
    switch status {
    case .founding:
      return String(localized: "Founding Family — free for life")
    case .comp:
      return String(localized: "Complimentary access")
    case .readOnly, .unknown:
      return isParent
        ? String(localized: "Read-only — subscription needed")
        : String(localized: "Your plan is read-only right now. A parent can choose a plan for your family.")
    case .trialing:
      guard countdownVisible else { return String(localized: "Free trial") }
      let ended = String(localized: "Free trial ended")
      if trialRunning == false { return ended }
      guard let days = trialDaysLeft(now: now) else {
        return trialRunning == true ? String(localized: "Free trial") : ended
      }
      return String(localized: "Free trial — \(TrialCopy.daysLeftPhrase(days))")
    case .active:
      guard isParent, let currentPeriodEnd else { return String(localized: "Active") }
      let date = currentPeriodEnd.formatted(date: .abbreviated, time: .omitted)
      return String(localized: "Active — renews \(date)")
    }
  }
}
