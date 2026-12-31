import SwiftUI

/// The suggestion for the message being written, when there is one.
struct ClosingNudgeSection: View {
  let composer: QuickCommunicationViewModel

  var body: some View {
    if let nudge = composer.closingNudge {
      ClosingNudgeCard(
        nudge: nudge, onUse: composer.useClosingQuestion,
        onDismiss: { composer.isClosingNudgeDismissed = true })
    }
  }
}

/// A dismissible suggestion to end the message with a question. Never blocks sending or changes
/// the message on its own. Mirrors web `ClosingNudge.vue`.
struct ClosingNudgeCard: View {
  let nudge: ClosingNudge
  let onUse: (ClosingNudge.Option) -> Void
  let onDismiss: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .top, spacing: 8) {
        Text(nudge.suggestion)
          .font(.brand(.subheadline))
          .frame(maxWidth: .infinity, alignment: .leading)
          .accessibilityIdentifier("closingNudgeSuggestion")
        Button(action: onDismiss) {
          Image(systemName: "xmark")
            .font(.brand(.caption, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Dismiss suggestion"))
        .accessibilityIdentifier("closingNudgeDismiss")
      }
      ForEach(nudge.options) { option in
        // Side by side when it fits, stacked at large text sizes.
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 12) {
            question(option).fixedSize()
            Spacer(minLength: 0)
            useButton(option)
          }
          VStack(alignment: .leading, spacing: 0) {
            question(option)
            useButton(option)
          }
        }
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.accentPrimary.opacity(0.08))
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .onAppear {
      AccessibilityNotification.Announcement(nudge.suggestion).post()
    }
  }

  private func question(_ option: ClosingNudge.Option) -> some View {
    Text("“\(option.question)”")
      .font(.brand(.subheadline))
      .accessibilityHidden(true)  // The button reads it.
  }

  private func useButton(_ option: ClosingNudge.Option) -> some View {
    Button("Use this") { onUse(option) }
      .font(.brand(.subheadline, weight: .medium))
      .frame(minHeight: 44)
      .accessibilityLabel(String(localized: "Use this: \(option.question)"))
      .accessibilityIdentifier("closingNudgeUse")
  }
}

#Preview {
  if let nudge = ClosingNudge.find(
    in: "Let me know if you're interested.", channel: .email, contact: .open, limit: nil) {
    ClosingNudgeCard(nudge: nudge, onUse: { _ in }, onDismiss: {}).padding()
  }
}
