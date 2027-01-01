import SwiftUI

/// Guardian-facing confirmation screen reached via a `/guardian/claim/:token`
/// link. Mirrors web's `pages/guardian/claim/[token].vue`.
struct GuardianClaimView: View {
  @State private var viewModel: GuardianClaimViewModel
  @FocusState private var focusedField: String?
  @Environment(\.dismiss) private var dismiss
  private static let errorID = "guardianClaim.error"

  init(viewModel: GuardianClaimViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    NavigationStack {
      ScrollViewReader { scroll in
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            switch viewModel.state {
            case .loading:
              ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            case .error(let message):
              Text(message)
                .foregroundStyle(Color.errorRed)
            case .confirmed:
              confirmedContent
            case .loaded(let details):
              loadedContent(details)
            }
          }
          .padding(24)
        }
        // A request error sits at the top, out of sight of the button that caused it.
        .onChange(of: viewModel.errorMessage) { _, message in
          if message != nil { withAnimation { scroll.scrollTo(Self.errorID, anchor: .top) } }
        }
      }
      .navigationTitle("Confirm account")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close") { dismiss() }
        }
      }
      .task { await viewModel.load() }
    }
  }

  @ViewBuilder
  private var confirmedContent: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label("You're connected!", systemImage: "checkmark.circle.fill")
        .font(.brand(.title3, weight: .semibold))
        .foregroundStyle(Color.successGreen)
      Text("Your athlete's account is confirmed. They now have full access to coach messaging and profile publishing.")
        .foregroundStyle(.secondary)
      Button("Done") { dismiss() }
        .buttonStyle(.borderedProminent)
    }
  }

  @ViewBuilder
  private func loadedContent(_ details: GuardianClaimDetails) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("\(details.playerName) wants you to confirm their Recruiting Compass account.")
        .font(.brand(.headline))

      if let errorMessage = viewModel.errorMessage {
        Text(errorMessage)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
          .id(Self.errorID)
      }

      if viewModel.isAuthenticated && !viewModel.isAuthenticatedAsGuardian {
        Text("You're signed in with a different account than \(details.guardianEmail). Sign out to confirm with the right one.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        SignOutButton(role: .destructive, action: viewModel.signOutToSwitchAccount) { Text("Sign out") }
          .buttonStyle(.bordered)
      } else if viewModel.isAuthenticated {
        consent(details)
        Button(action: { Task { await viewModel.confirm() } }) {
          if viewModel.isConfirming {
            ProgressView().tint(.white)
          } else {
            Text("Confirm")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(viewModel.isConfirming)
      } else if viewModel.isCreatingAccount {
        createAccountForm(details)
      } else {
        signInForm(details)
      }
    }
  }

  private func consent(_ details: GuardianClaimDetails) -> some View {
    GuardianConsentView(
      athleteName: details.playerName,
      isAccepted: $viewModel.consentAccepted,
      error: viewModel.consentError
    )
  }

  @ViewBuilder
  private func signInForm(_ details: GuardianClaimDetails) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Sign in with \(details.guardianEmail) to confirm.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)

      LoginFormField(
        label: String(localized: "Email"),
        placeholder: "your.email@example.com",
        icon: "envelope",
        text: $viewModel.loginEmail,
        error: .constant(nil),
        isSecure: false,
        keyboardType: .emailAddress,
        textContentType: .emailAddress,
        onBlur: {},
        focusedField: $focusedField,
        fieldID: FormFieldKey.email.rawValue
      )
      .onSubmit { focusedField = FormFieldKey.password.rawValue }
      LoginFormField(
        label: String(localized: "Password"),
        placeholder: "Password",
        icon: "lock",
        text: $viewModel.loginPassword,
        error: .constant(nil),
        isSecure: true,
        keyboardType: .default,
        textContentType: .password,
        onBlur: {},
        focusedField: $focusedField,
        fieldID: FormFieldKey.password.rawValue,
        submitLabel: .done
      )
      .onSubmit {
        focusedField = nil
        Task { await viewModel.confirm() }
      }

      consent(details)

      Button(action: { Task { await viewModel.confirm() } }) {
        if viewModel.isConfirming {
          ProgressView().tint(.white)
        } else {
          Text("Sign in & confirm")
        }
      }
      .buttonStyle(.borderedProminent)
      .disabled(viewModel.isConfirming || viewModel.loginEmail.isEmpty || viewModel.loginPassword.isEmpty)

      Button("New here? Create an account") {
        viewModel.errorMessage = nil
        viewModel.isCreatingAccount = true
      }
      .font(.brand(.footnote))
      .accessibilityIdentifier("guardianClaim.showCreateAccount")
    }
    .keyboardFieldNavigation(focusedField: $focusedField, order: [FormFieldKey.email, .password].map(\.rawValue))
  }

  @ViewBuilder
  private func createAccountForm(_ details: GuardianClaimDetails) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Create your account with \(details.guardianEmail) to confirm.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)

      LoginFormField(
        label: String(localized: "First name"),
        placeholder: "John",
        icon: "person",
        text: $viewModel.signupFirstName,
        error: .constant(nil),
        isSecure: false,
        keyboardType: .default,
        textContentType: .givenName,
        capitalization: .words,
        onBlur: {},
        focusedField: $focusedField,
        fieldID: FormFieldKey.firstName.rawValue
      )
      .onSubmit { focusedField = FormFieldKey.lastName.rawValue }
      LoginFormField(
        label: String(localized: "Last name"),
        placeholder: "Smith",
        icon: "person",
        text: $viewModel.signupLastName,
        error: .constant(nil),
        isSecure: false,
        keyboardType: .default,
        textContentType: .familyName,
        capitalization: .words,
        onBlur: {},
        focusedField: $focusedField,
        fieldID: FormFieldKey.lastName.rawValue
      )
      .onSubmit { focusedField = FormFieldKey.signupPassword.rawValue }
      signupPasswordFields

      consent(details)

      Button(
        action: { Task { await viewModel.createAccountAndConfirm() } },
        label: {
          if viewModel.isConfirming {
            ProgressView().tint(.white)
          } else {
            Text("Create account & confirm")
          }
        }
      )
      .buttonStyle(.borderedProminent)
      .disabled(viewModel.isConfirming)
      .accessibilityIdentifier("guardianClaim.createAccount")

      Button("Already have an account? Sign in") {
        viewModel.errorMessage = nil
        viewModel.isCreatingAccount = false
      }
      .font(.brand(.footnote))
      .accessibilityIdentifier("guardianClaim.showSignIn")
    }
    .keyboardFieldNavigation(
      focusedField: $focusedField,
      order: [FormFieldKey.firstName, .lastName, .signupPassword, .signupConfirmPassword].map(\.rawValue)
    )
  }

  @ViewBuilder
  private var signupPasswordFields: some View {
    LoginFormField(
      label: String(localized: "Password"),
      placeholder: "Create a strong password",
      icon: "lock",
      text: $viewModel.signupPassword,
      error: .constant(nil),
      isSecure: true,
      keyboardType: .default,
      textContentType: .newPassword,
      onBlur: {},
      focusedField: $focusedField,
      fieldID: FormFieldKey.signupPassword.rawValue
    )
    .onSubmit { focusedField = FormFieldKey.signupConfirmPassword.rawValue }
    PasswordStrengthIndicator(password: viewModel.signupPassword)
      .padding(.horizontal, 16)
    LoginFormField(
      label: String(localized: "Confirm password"),
      placeholder: "Re-enter your password",
      icon: "lock.fill",
      text: $viewModel.signupConfirmPassword,
      error: .constant(nil),
      isSecure: true,
      keyboardType: .default,
      textContentType: .newPassword,
      onBlur: {},
      focusedField: $focusedField,
      fieldID: FormFieldKey.signupConfirmPassword.rawValue,
      submitLabel: .done
    )
    .onSubmit { focusedField = nil }
  }
}
