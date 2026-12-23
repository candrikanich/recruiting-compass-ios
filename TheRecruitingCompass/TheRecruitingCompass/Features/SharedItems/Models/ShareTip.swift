import Foundation

/// Shown once, to someone who just typed in an event that has a web page: they could have shared the page instead.
/// The share sheet lists the app under its Home Screen name, myCompass, so that is the name to look for.
enum ShareTip {
  static let message = String(localized: """
    Next time, start from the event's web page: in Safari, tap Share, then myCompass. \
    We'll fill in what the page says for you to check.
    """)

  private static let shownKey = "shareTip.shown"

  /// True the first time an event with a link is created.
  static func claim(eventLink: String, defaults: UserDefaults = .standard) -> Bool {
    guard !eventLink.trimmingCharacters(in: .whitespaces).isEmpty, !defaults.bool(forKey: shownKey) else { return false }
    defaults.set(true, forKey: shownKey)
    return true
  }
}
