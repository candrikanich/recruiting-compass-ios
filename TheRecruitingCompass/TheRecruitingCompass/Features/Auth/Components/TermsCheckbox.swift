import SwiftUI

struct TermsCheckbox: View {
  private static let spacing: CGFloat = 10
  /// The square symbol draws wider than its font size; a fixed width keeps the links lined up under the text.
  private static let glyphWidthRatio: CGFloat = 1.2

  @Binding var isChecked: Bool
  let onTermsPressed: () -> Void
  let onPrivacyPressed: () -> Void
  @ScaledMetric(relativeTo: .body) private var checkboxSize: CGFloat = 18

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button(action: { isChecked.toggle() }) {
        HStack(spacing: Self.spacing) {
          Image(systemName: isChecked ? "checkmark.square.fill" : "square")
            .font(.system(size: checkboxSize))
            .frame(width: checkboxSize * Self.glyphWidthRatio)
            .foregroundStyle(isChecked ? Color.accentPrimary : Color.iconGray)
            .accessibilityHidden(true)

          Text("I agree to the")
            .font(.brand(.footnote))
            .foregroundStyle(Color.tertiaryText)
        }
      }
      .buttonStyle(.tapTarget)
      .accessibilityLabel(String(localized: "I agree to the Terms of Service and Privacy Policy"))
      .accessibilityValue(isChecked ? "Checked" : "Unchecked")
      .accessibilityAddTraits(.isButton)
      .accessibilityHint("Double tap to toggle agreement")

      HStack(spacing: 0) {
        Button(action: onTermsPressed) {
          Text("Terms of Service")
            .font(.brand(.footnote, weight: .semibold))
            .foregroundStyle(Color.accentPrimary)
            .underline()
        }
        .buttonStyle(.tapTarget)
        .accessibilityLabel(String(localized: "Read Terms of Service"))
        .accessibilityHint("Opens Terms of Service")

        Text(" and ")
          .font(.brand(.footnote))
          .foregroundStyle(Color.tertiaryText)
          .accessibilityHidden(true)

        Button(action: onPrivacyPressed) {
          Text("Privacy Policy")
            .font(.brand(.footnote, weight: .semibold))
            .foregroundStyle(Color.accentPrimary)
            .underline()
        }
        .buttonStyle(.tapTarget)
        .accessibilityLabel(String(localized: "Read Privacy Policy"))
        .accessibilityHint("Opens Privacy Policy")
      }
      .padding(.leading, checkboxSize * Self.glyphWidthRatio + Self.spacing)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

#Preview {
  @Previewable @State var isChecked = false

  return VStack {
    TermsCheckbox(
      isChecked: $isChecked,
      onTermsPressed: { },
      onPrivacyPressed: { }
    )

    Spacer()
  }
  .padding()
}
