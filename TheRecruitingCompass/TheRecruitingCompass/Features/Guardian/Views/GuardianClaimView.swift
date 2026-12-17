import SwiftUI

/// Guardian-facing confirmation screen reached via a `/guardian/claim/:token`
/// link. Mirrors web's `pages/guardian/claim/[token].vue`.
struct GuardianClaimView: View {
  @State private var viewModel: GuardianClaimViewModel
  @FocusState private var focusedField: String?
  @Environment(\.dismiss) private var dismiss

  init(viewModel: GuardianClaimViewModel) {
    _viewModel = State(initialValue: viewModel)
  }

  var body: some View {
    NavigationStack {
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
      }

      if viewModel.isAuthenticated && !viewModel.isAuthenticatedAsGuardian {
        Text("You're signed in with a different account than \(details.guardianEmail). Sign out to confirm with the right one.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        Button("Sign out", role: .destructive) { Task { await viewModel.signOutToSwitchAccount() } }
          .buttonStyle(.bordered)
      } else if viewModel.isAuthenticated {
        Button(action: { Task { await viewModel.confirm() } }) {
          if viewModel.isConfirming {
            ProgressView().tint(.white)
          } else {
            Text("Confirm")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(viewModel.isConfirming)
      } else {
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
          fieldID: "email"
        )
        .onSubmit { focusedField = "password" }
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
          fieldID: "password",
          submitLabel: .done
        )
        .onSubmit {
          focusedField = nil
          Task { await viewModel.confirm() }
        }

        Button(action: { Task { await viewModel.confirm() } }) {
          if viewModel.isConfirming {
            ProgressView().tint(.white)
          } else {
            Text("Sign in & confirm")
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(viewModel.isConfirming || viewModel.loginEmail.isEmpty || viewModel.loginPassword.isEmpty)

        Text("Don't have an account yet? Create one with this same email from the app's sign-in screen, then come back to this link.")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
    .keyboardFieldNavigation(focusedField: $focusedField, order: ["email", "password"])
  }
}
