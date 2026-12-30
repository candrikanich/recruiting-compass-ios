import SwiftUI

/// Asked once a reply has been copied or handed to another app, which can't tell us if it went.
struct CoachTextSentQuestion: View {
  let error: String?
  let isBusy: Bool
  let onSent: () -> Void
  let onNotYet: () -> Void
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let buttons = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    VStack(alignment: .leading, spacing: 8) {
      Text("Did you send it?")
        .font(.brand(.headline))
        .accessibilityAddTraits(.isHeader)
      Text("We only add it to your history if you say yes.")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
      if let error { CoachTextErrorLabel(text: "\(error) Try again.") }
      buttons {
        Button(action: onSent) {
          Text("Yes, I sent it").frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("coachTextReplySentYes")
        Button(action: onNotYet) {
          Text("Not yet").frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityIdentifier("coachTextReplySentNo")
      }
      .font(.brand(.body, weight: .medium))
      .disabled(isBusy)
    }
    .padding(16)
    .background(Color(uiColor: .secondarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: 12))
  }
}

/// An error next to what it's about, with an icon so it never relies on colour alone.
struct CoachTextErrorLabel: View {
  let text: LocalizedStringKey

  var body: some View {
    Label { Text(text) } icon: {
      Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true)
    }
    .font(.brand(.caption, weight: .medium))
    .foregroundStyle(Color.errorRed)
    .accessibilityIdentifier("coachTextReplyError")
  }
}
