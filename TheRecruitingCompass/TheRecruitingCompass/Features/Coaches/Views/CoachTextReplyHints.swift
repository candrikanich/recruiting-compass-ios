import SwiftUI

/// Tips on the reply as it reads right now. Never holds a send.
struct CoachTextReplyHints: View {
  let hints: [ReplyHint]
  /// The preview stays alive under the edit screen, and only the one on top should speak.
  var isOnTop = true

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(hints, id: \.self) { hint in
        Label { Text("**Tip:** \(hint.tip)") } icon: {
          Image(systemName: "lightbulb").accessibilityHidden(true)
        }
        .font(.brand(.caption))
        .foregroundStyle(.primary)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemBackground))
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("coachTextReplyHint")
      }
    }
    .onAppear { announce(hints) }
    .onChange(of: hints) { old, new in
      if isOnTop { announce(new.filter { !old.contains($0) }) }
    }
  }

  /// Waits its turn, so it never talks over the screen's title or what's being typed.
  private func announce(_ added: [ReplyHint]) {
    guard !added.isEmpty else { return }
    var message = AttributedString(added.map(\.tip).joined(separator: " "))
    message.accessibilitySpeechAnnouncementPriority = .low
    AccessibilityNotification.Announcement(message).post()
  }
}

/// No dates: they depend on the division, sport and grade, and they change.
struct CoachTextContactRulesNote: View {
  var body: some View {
    Text("Contact rules depend on division, sport and grade. Check the current NCAA, NAIA or NJCAA rules.")
      .font(.brand(.caption))
      .foregroundStyle(.secondary)
      .accessibilityIdentifier("coachTextReplyContactRules")
  }
}
