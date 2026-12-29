import SwiftUI

struct PasswordFormField: View {
  let label: String
  let placeholder: String
  @Binding var text: String
  @Binding var error: String?
  @Binding var isPasswordVisible: Bool
  let onBlur: () -> Void
  var focusedField: FocusState<String?>.Binding?
  var fieldID: String?
  var submitLabel: SubmitLabel = .next
  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 20

  private var accessibilityErrorValue: String {
    error.map { "Error: \($0)" } ?? ""
  }

  @ViewBuilder
  private var inputField: some View {
    Group {
      if isPasswordVisible {
        TextField(placeholder, text: $text)
      } else {
        SecureField(placeholder, text: $text)
      }
    }
    .foregroundStyle(Color.primary)
    .accessibilityLabel(label)
    .accessibilityValue(accessibilityErrorValue)
    .autocorrectionDisabled()
    .textInputAutocapitalization(.never)
    .modifier(FocusableFieldModifier(focusedField: focusedField, fieldID: fieldID, submitLabel: submitLabel))
    .modifier(ValidateOnBlurModifier(
      text: text, hasError: error != nil, isPasswordVisible: isPasswordVisible, onBlur: onBlur
    ))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.brand(.footnote, weight: .semibold))
        .foregroundStyle(Color.primary)
        .accessibilityHidden(true)

      HStack(spacing: 12) {
        Image(systemName: "lock")
          .foregroundStyle(Color.secondary)
          .frame(width: iconWidth)
          .accessibilityHidden(true)

        inputField

        Button(action: { isPasswordVisible.toggle() }) {
          Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
            .symbolSwap(on: isPasswordVisible, bounce: false)
            .foregroundStyle(Color.secondary)
            .frame(width: iconWidth)
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityLabel(isPasswordVisible ? String(localized: "Hide password") : String(localized: "Show password"))
        .accessibilityHint("Toggle to \(isPasswordVisible ? "hide" : "show") password characters")
      }
      .padding(12)
      .background(Color(uiColor: .secondarySystemBackground))
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(error != nil ? Color.errorRed : Color(uiColor: .separator), lineWidth: 1)
      )
      .clipShape(.rect(cornerRadius: 8))

      if let error {
        Text(error)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
          .accessibilityLabel(String(localized: "Error: \(error)"))
      }
    }
    .accessibilityElement(children: .contain)
  }
}

#Preview {
  @Previewable @State var text = ""
  @Previewable @State var error: String?
  @Previewable @State var isVisible = false

  PasswordFormField(
    label: String(localized: "New password"),
    placeholder: "Enter your new password",
    text: $text,
    error: $error,
    isPasswordVisible: $isVisible,
    onBlur: {}
  )
  .padding()
}
