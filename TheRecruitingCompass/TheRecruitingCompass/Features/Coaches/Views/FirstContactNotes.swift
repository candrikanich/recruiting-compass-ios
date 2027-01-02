import SwiftUI

/// What a first email to a coach is shown with: a note for a parent, a tip about the opening line and
/// what silence can mean. Mirrors web `FirstContactNotes.vue`.
struct FirstContactNotes: View {
  let goals: MessageGoalsViewModel
  let isParent: Bool
  let athleteName: String
  /// The message is on screen, rather than still being asked about.
  let isWritten: Bool

  var body: some View {
    if goals.isFirstEmail {
      VStack(alignment: .leading, spacing: 12) {
        if isParent {
          Text("""
            This email goes out in \(athleteName)'s name. Coaches want to hear from the athlete, so ask \(athleteName) \
            to read it and send it.
            """)
            .font(.brand(.subheadline))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Color.warningOrange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityIdentifier("parentSenderNote")
        }
        if isWritten {
          if goals.showsOpeningTip { tip }
          Text(goals.replyNote)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("replyNote")
        }
      }
    }
  }

  @ViewBuilder
  private var tip: some View {
    HStack(alignment: .top, spacing: 8) {
      Text("Try opening with something specific about this program. Your name can come next.")
        .font(.brand(.subheadline))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("openingTip")
      Button {
        goals.isTipDismissed = true
      } label: {
        Image(systemName: "xmark")
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .accessibilityLabel("Dismiss tip")
      .accessibilityIdentifier("openingTipDismiss")
    }
    .padding(.leading, 12)
    .background(Color.accentPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
  }
}
