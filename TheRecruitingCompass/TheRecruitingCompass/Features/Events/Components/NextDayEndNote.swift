import SwiftUI

extension EnvironmentValues {
  @Entry var accessibilityAnnouncer: any AccessibilityAnnouncing = AccessibilityAnnouncer()
}

/// Says under the times that the event is saved as ending a day later than it starts.
struct NextDayEndNote: View {
  let day: String

  var body: some View {
    Text(EventEnd.note(day))
      .font(.brand(.footnote))
      .foregroundStyle(.secondary)
      .accessibilityIdentifier("next-day-end-note")
  }
}

extension View {
  /// Reads the next-day end out when it appears, moves or goes. Goes on the whole form: a row that has
  /// scrolled away isn't there to notice.
  func announcesNextDayEnd(_ day: String?) -> some View {
    modifier(NextDayEndAnnouncement(day: day))
  }
}

private struct NextDayEndAnnouncement: ViewModifier {
  let day: String?
  @Environment(\.accessibilityAnnouncer) private var announcer

  func body(content: Content) -> some View {
    content.onChange(of: day) { _, newDay in
      announcer.announce(EventEnd.announcement(newDay))
    }
  }
}
