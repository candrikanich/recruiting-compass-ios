import SwiftUI

/// What silence after a message can mean, and the rule behind it. A date shows only when its rule was checked
/// against its source; otherwise it sends the family to the current rules. Mirrors web `describeNoReply`.
struct ContactRuleNote: View {
  /// Nil where the note isn't about one coach.
  var window: ContactWindowResult?

  private static let currentRules = URL(string: "https://www.ncaa.org")

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(verbatim: Self.text(for: window)).foregroundStyle(Color.secondary)
      if let checked = Self.checkedRule(window) {
        Link("See the rule, checked \(checked.on)", destination: checked.source).frame(minHeight: 44)
      } else if let url = Self.currentRules {
        Link("Check current NCAA rules", destination: url).frame(minHeight: 44)
      }
    }
    .font(.brand(.subheadline))
    .foregroundStyle(Color.accentPrimary)
    .accessibilityIdentifier("contactRuleNote")
  }

  static func text(for window: ContactWindowResult?) -> String {
    let reassurance = String(localized: "No reply doesn't always mean no interest.")
    if window?.status == .open { return reassurance }
    if window?.status == .before, let opensOn = window?.opensOn {
      return reassurance + " " + String(localized: """
        For your grade and sport, coaches can't call or message you until \(DateFormatting.mediumDate(opensOn)). \
        You can write to them first.
        """)
    }
    return reassurance + " " + String(
      localized: "Depending on your sport, division and grade, a coach may not be allowed to answer yet.")
  }

  static func checkedRule(_ window: ContactWindowResult?) -> (source: URL, on: String)? {
    guard let window, window.status != .unknown, let source = window.rule?.sourceUrl.flatMap(URL.init(string:)),
          let day = window.rule?.lastVerifiedOn else { return nil }
    return (source, DateFormatting.isoDateString(day))
  }
}
