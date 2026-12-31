import Foundation

/// Decides whether the analytics setting a session refresh read is newer than the one the app shows. A refresh
/// may have read the account before the setting changed here, or before a refresh that has already answered.
struct AnalyticsSettingOrder {
  private var refreshCount = 0
  /// A refresh numbered this or lower may have read the previous choice.
  private var outdatedThrough = 0

  mutating func refreshStarted() -> Int {
    refreshCount += 1
    return refreshCount
  }

  mutating func edited(from old: User?, to new: User) {
    // An opt-out counts even when it changes nothing here: a refresh still reading may bring back sharing.
    if new.analyticsOptOut == true || new.analyticsOptOut != old?.analyticsOptOut {
      outdatedThrough = refreshCount
    }
  }

  /// The session to publish when `refresh` answers with `fetched` while the app shows `shown`.
  mutating func resolve(_ fetched: Session, refresh: Int, shown: Session?) -> Session {
    if refresh <= outdatedThrough, let shown, shown.user.id == fetched.user.id {
      return fetched.with(user: fetched.user.withAnalyticsOptOut(shown.user.analyticsOptOut))
    }
    if fetched.user.analyticsOptOut != nil { outdatedThrough = max(outdatedThrough, refresh) }
    return fetched.keepingAnalyticsSetting(from: shown)
  }
}
