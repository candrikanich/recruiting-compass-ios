import SwiftUI

/// Runs `onBlur` when focus leaves the field, however it leaves: Return, the keyboard arrows, a tap elsewhere.
struct ValidateOnBlurModifier: ViewModifier {
  let text: String
  let hasError: Bool
  /// Showing or hiding a password swaps the field underneath, which drops focus while someone is still typing.
  var isPasswordVisible = false
  let onBlur: () -> Void

  @FocusState private var isFocused: Bool
  @State private var wasPasswordVisible = false

  func body(content: Content) -> some View {
    content
      .focused($isFocused)
      .onChange(of: isFocused) { _, focused in
        if focused {
          wasPasswordVisible = isPasswordVisible
        } else if wasPasswordVisible == isPasswordVisible, Self.shouldValidate(text: text, hasError: hasError) {
          onBlur()
        }
      }
  }

  /// Passing through an empty field isn't a mistake yet; submitting still catches it.
  static func shouldValidate(text: String, hasError: Bool) -> Bool {
    !text.isEmpty || hasError
  }
}
