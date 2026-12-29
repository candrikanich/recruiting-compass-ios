import SwiftUI

struct ResetPasswordView: View {
  @State private var viewModel: ResetPasswordViewModel
  @State private var showForgotPassword = false
  @FocusState private var focusedField: String?
  @Environment(\.dismiss) var dismiss
  @Environment(\.sizeCategory) var sizeCategory
  @Environment(\.horizontalSizeClass) private var sizeClass
  @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 48

  init(authManager: AuthManager? = nil) {
    let manager = authManager ?? .shared
    _viewModel = State(initialValue: ResetPasswordViewModel(authManager: manager))
  }

  init(viewModel: ResetPasswordViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    ZStack {
      Color.Brand.forest600
      .ignoresSafeArea()

      VStack(spacing: 0) {
        HStack {
          Button(action: { dismiss() }) {
            HStack(spacing: 4) {
              Image(systemName: "arrow.left")
                .font(.brand(.footnote, weight: .semibold))
                .accessibilityHidden(true)
              Text("Back")
                .font(.brand(.footnote, weight: .semibold))
            }
            .foregroundStyle(Color.darkSlate)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
          }
          .accessibilityLabel(String(localized: "Back to previous screen"))
          Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)

        ScrollView {
          stateContent
        }
        .navigationDestination(isPresented: $showForgotPassword) {
          ForgotPasswordView()
        }
        .background(Color.white.opacity(0.95))
        .clipShape(.rect(cornerRadius: 16))
        .colorScheme(.light)
        .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
        .padding(24)

        Spacer()
      }
    }
    .navigationBarBackButtonHidden(true)
    .onChange(of: viewModel.shouldNavigateToLogin) { _, shouldNavigate in
      if shouldNavigate {
        dismiss()
      }
    }
  }

  // MARK: - State Content

  @ViewBuilder
  private var stateContent: some View {
    switch viewModel.state {
    case .form:
      formContent
    case .resetting:
      formContent
    case .success:
      successContent
    case .error(let message):
      errorContent(message: message)
    }
  }

  // MARK: - Form State

  private let fieldOrder: [FormFieldKey] = [.newPassword, .confirmPassword]

  @ViewBuilder
  private var formContent: some View {
    VStack(spacing: 24) {
      Image(systemName: "lock.rotation")
        .font(.system(size: iconSize))
        .foregroundStyle(Color.accentPrimary)
        .padding(.vertical, 12)
        .scaleEffect(sizeCategory >= .extraLarge ? 1.08 : 1.0)
        .accessibilityHidden(true)

      VStack(spacing: 8) {
        Text("Reset password")
          .font(.brand(.title3, weight: .semibold))
          .foregroundStyle(Color.darkSlate)

        Text("Enter your new password below.")
          .font(.brand(.footnote))
          .foregroundStyle(Color.secondaryText)
      }

      PasswordFormField(
        label: String(localized: "New password"),
        placeholder: "Enter your new password",
        text: $viewModel.newPassword,
        error: viewModel.errorBinding(for: .newPassword),
        isPasswordVisible: $viewModel.isPasswordVisible,
        onBlur: viewModel.validateNewPassword,
        focusedField: $focusedField,
        fieldID: FormFieldKey.newPassword.rawValue
      )
      .disabled(viewModel.isLoading)
      .onSubmit { focusedField = FormFieldKey.confirmPassword.rawValue }

      PasswordStrengthIndicator(password: viewModel.newPassword)
        .padding(.horizontal, 16)

      PasswordFormField(
        label: String(localized: "Confirm password"),
        placeholder: "Re-enter your new password",
        text: $viewModel.confirmPassword,
        error: viewModel.errorBinding(for: .confirmPassword),
        isPasswordVisible: $viewModel.isPasswordVisible,
        onBlur: viewModel.validateConfirmPassword,
        focusedField: $focusedField,
        fieldID: FormFieldKey.confirmPassword.rawValue,
        submitLabel: .done
      )
      .disabled(viewModel.isLoading)
      .onSubmit { focusedField = nil }

      if !viewModel.confirmPassword.isEmpty {
        passwordMatchIndicator
      }

      Button(action: {
        Task {
          await viewModel.resetPassword()
          if let field = viewModel.fieldErrors.firstInvalid(in: fieldOrder) { focusedField = field.rawValue }
        }
      }) {
        HStack {
          Text(viewModel.isLoading ? String(localized: "Resetting...") : String(localized: "Reset password"))
            .font(.brand(.callout, weight: .semibold))

          if viewModel.isLoading {
            ProgressView()
              .tint(.white)
          }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 48)
        .foregroundStyle(.white)
        .background(
          Color.accentFill
        )
        .clipShape(.rect(cornerRadius: 8))
        .opacity(viewModel.isButtonDisabled ? 0.5 : 1)
        .disabled(viewModel.isButtonDisabled)
      }
      .accessibilityLabel(viewModel.isLoading ? String(localized: "Resetting password") : String(localized: "Reset password"))
      .accessibilityHint("Sets your new password")
    }
    .keyboardFieldNavigation(focusedField: $focusedField, order: fieldOrder.map(\.rawValue))
    .padding(32)
  }

  // MARK: - Password Match Indicator

  @ViewBuilder
  private var passwordMatchIndicator: some View {
    HStack(spacing: 6) {
      Image(systemName: viewModel.passwordsMatch ? "checkmark.circle.fill" : "xmark.circle.fill")
        .foregroundStyle(viewModel.passwordsMatch
          ? Color.successGreen
          : Color.errorRed)
        .accessibilityHidden(true)

      Text(viewModel.passwordsMatch ? String(localized: "Passwords match") : String(localized: "Passwords do not match"))
        .font(.brand(.caption))
        .foregroundStyle(viewModel.passwordsMatch
          ? Color.successGreen
          : Color.errorRed)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(viewModel.passwordsMatch ? String(localized: "Passwords match") : String(localized: "Passwords do not match"))
  }

  // MARK: - Success State

  @ViewBuilder
  private var successContent: some View {
    VStack(spacing: 24) {
      ResetStatusIcon(outcome: .success)

      VStack(spacing: 8) {
        Text("Password reset!")
          .font(.brand(.title3, weight: .semibold))
          .foregroundStyle(Color.darkSlate)

        Text("Your password has been updated successfully.")
          .font(.brand(.footnote))
          .foregroundStyle(Color.secondaryText)
          .multilineTextAlignment(.center)
      }

      Text("Redirecting to login in \(viewModel.successCountdown)s...")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondaryText)
        .accessibilityLabel(String(localized: "Redirecting to login in \(viewModel.successCountdown) seconds"))

      Button(action: { dismiss() }) {
        Text("Sign in now")
          .font(.brand(.callout, weight: .semibold))
          .frame(maxWidth: .infinity)
          .frame(minHeight: 48)
          .foregroundStyle(.white)
          .background(
            Color.accentFill
          )
          .clipShape(.rect(cornerRadius: 8))
      }
      .accessibilityLabel(String(localized: "Sign in now"))
      .accessibilityHint("Navigate to the login screen")
    }
    .padding(32)
  }

  // MARK: - Error State

  private func errorContent(message: String) -> some View {
    VStack(spacing: 24) {
      ResetStatusIcon(outcome: .failure)

      VStack(spacing: 8) {
        Text("Invalid link")
          .font(.brand(.title3, weight: .semibold))
          .foregroundStyle(Color.darkSlate)

        Text("This password reset link is no longer valid.")
          .font(.brand(.footnote))
          .foregroundStyle(Color.secondaryText)
          .multilineTextAlignment(.center)
      }

      ErrorBanner(
        message: message,
        onDismiss: {}
      )

      Button(action: { showForgotPassword = true }) {
        Text("Request new link")
          .font(.brand(.callout, weight: .semibold))
          .frame(maxWidth: .infinity)
          .frame(minHeight: 48)
          .foregroundStyle(.white)
          .background(
            Color.accentFill
          )
          .clipShape(.rect(cornerRadius: 8))
      }
      .accessibilityLabel(String(localized: "Request a new password reset link"))

      Button(action: { dismiss() }) {
        HStack(spacing: 4) {
          Image(systemName: "arrow.left")
            .font(.brand(.caption, weight: .semibold))
            .accessibilityHidden(true)
          Text("Back to login")
            .font(.brand(.footnote, weight: .semibold))
        }
        .foregroundStyle(Color.tertiaryText)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
      }
      .accessibilityLabel(String(localized: "Back to login screen"))
    }
    .padding(32)
  }
}

#Preview {
  NavigationStack {
    ResetPasswordView()
  }
}
