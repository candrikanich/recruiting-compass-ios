import SwiftUI

struct InviteJoinView: View {
  @State var viewModel: InviteJoinViewModel
  @State private var presentedLegal: LegalDocument?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ZStack {
        Color.Brand.forest600
          .ignoresSafeArea()

        InviteJoinStateContent(viewModel: viewModel, presentedLegal: $presentedLegal, dismiss: dismiss)
          .background(Color.white.opacity(0.95))
          .clipShape(.rect(cornerRadius: 16))
          .colorScheme(.light)
          .padding(.horizontal, 24)
          .padding(.vertical, 24)
      }
      .navigationTitle("Join family")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close") { dismiss() }
        }
      }
    }
    .task { await viewModel.loadInvite() }
    .onChange(of: viewModel.navigateToDashboard) { _, navigates in
      if navigates { dismiss() }
    }
    .sheet(item: $presentedLegal) { $0.view }
    .sheet(isPresented: $viewModel.showBirthdayConfirmStep) {
      InviteJoinBirthdayConfirmView(viewModel: viewModel)
        .presentationDetents([.medium])
    }
    .toast(
      isShowing: Binding(
        get: { viewModel.showSuccessToast },
        set: { viewModel.showSuccessToast = $0 }
      ),
      message: Binding(
        get: { viewModel.successMessage },
        set: { viewModel.successMessage = $0 }
      ),
      type: .success,
      duration: 2.0
    )
    .toast(
      isShowing: Binding(
        get: { viewModel.showBirthdaySaveFailedToast },
        set: { viewModel.showBirthdaySaveFailedToast = $0 }
      ),
      message: Binding(
        get: { viewModel.birthdaySaveFailedMessage },
        set: { viewModel.birthdaySaveFailedMessage = $0 }
      ),
      type: .error,
      duration: 3.0
    )
  }
}

private struct InviteJoinStateContent: View {
  @Bindable var viewModel: InviteJoinViewModel
  @Binding var presentedLegal: LegalDocument?
  let dismiss: DismissAction

  var body: some View {
    switch viewModel.state {
    case .loading:
      InviteJoinLoadingView()
    case .error(let err):
      InviteJoinErrorView(error: err, dismiss: dismiss)
    case .declined:
      InviteJoinDeclinedView(dismiss: dismiss)
    case .loaded(let invite):
      InviteJoinInviteContent(invite: invite, viewModel: viewModel, presentedLegal: $presentedLegal)
    }
  }
}

private struct InviteJoinLoadingView: View {
  var body: some View {
    VStack(spacing: 16) {
      ProgressView()
      Text("Loading invite...")
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct InviteJoinErrorView: View {
  let error: InviteError
  let dismiss: DismissAction

  var body: some View {
    VStack(spacing: 16) {
      Image(systemName: iconForError(error))
        .font(.system(size: 48))
        .foregroundStyle(colorForError(error))
        .accessibilityHidden(true)

      Text(titleForError(error))
        .font(.brand(.title3, weight: .semibold))
        .multilineTextAlignment(.center)

      Text(error.errorDescription ?? "")
        .font(.brand(.body))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)

      if error == .alreadyAccepted {
        Button("Go to Home") { dismiss() }
          .buttonStyle(.borderedProminent)
          .padding(.top, 8)
      }
    }
    .padding(32)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct InviteJoinDeclinedView: View {
  let dismiss: DismissAction

  var body: some View {
    VStack(spacing: 16) {
      Image(systemName: "hand.raised")
        .font(.system(size: 48))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)

      Text("Invitation declined")
        .font(.brand(.title3, weight: .semibold))
        .multilineTextAlignment(.center)

      Text("You've declined this invitation. No action is needed.")
        .font(.brand(.body))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)

      Button("Close") { dismiss() }
        .buttonStyle(.borderedProminent)
        .padding(.top, 8)
    }
    .padding(32)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private func iconForError(_ error: InviteError) -> String {
  switch error {
  case .expired: return "clock.badge.xmark"
  case .alreadyAccepted: return "checkmark.circle"
  case .notFound: return "link.badge.plus"
  case .serverError: return "exclamationmark.triangle"
  }
}

private func colorForError(_ error: InviteError) -> Color {
  switch error {
  case .alreadyAccepted: return Color.successGreen
  default: return .orange
  }
}

private func titleForError(_ error: InviteError) -> String {
  switch error {
  case .expired: return String(localized: "This invite has expired")
  case .alreadyAccepted: return String(localized: "Already connected")
  case .notFound: return String(localized: "Invite not found")
  case .serverError: return String(localized: "Couldn't load this invite")
  }
}

private struct InviteJoinInviteContent: View {
  let invite: InviteDetails
  @Bindable var viewModel: InviteJoinViewModel
  @Binding var presentedLegal: LegalDocument?

  @ViewBuilder
  private var inviteHeading: some View {
    if let label = invite.serverLabel {
      Text("You're invited to join \(label) on The Recruiting Compass")
        .font(.brand(.title2, weight: .bold))
        .multilineTextAlignment(.center)
    } else {
      Text("You're invited to join")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
      Text("\(invite.familyName)'s recruiting journey")
        .font(.brand(.title2, weight: .bold))
        .multilineTextAlignment(.center)
    }
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 24) {
        VStack(spacing: 8) {
          inviteHeading
          Text(invite.invitationMessage)
          .font(.brand(.body))
          .foregroundStyle(.secondary)
          Text(FirstRunCopy.intro)
            .font(.brand(.subheadline))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
        }
        .padding(.top, 16)

        if let error = viewModel.errorMessage {
          ErrorBanner(message: error, onDismiss: { viewModel.errorMessage = nil })
        }

        if viewModel.isAuthenticated {
          InviteJoinAuthenticatedConnectSection(invite: invite, viewModel: viewModel)
        } else if viewModel.showsLoginSection(for: invite) {
          InviteJoinLoginSection(invite: invite, viewModel: viewModel)
          switchAuthModeButton(title: "Don't have an account? Sign up") {
            viewModel.authModeOverride = false
          }
        } else {
          InviteJoinSignupSection(invite: invite, viewModel: viewModel, presentedLegal: $presentedLegal)
          switchAuthModeButton(title: "Already have an account? Log in") {
            viewModel.authModeOverride = true
          }
        }
      }
      .padding(24)
    }
  }
}

private func switchAuthModeButton(title: String, action: @escaping () -> Void) -> some View {
  Button(title, action: action)
    .font(.brand(.subheadline))
    .buttonStyle(.plain)
    .foregroundStyle(Color.accentColor)
}

private struct InviteJoinAuthenticatedConnectSection: View {
  let invite: InviteDetails
  @Bindable var viewModel: InviteJoinViewModel

  var body: some View {
    VStack(spacing: 12) {
      AsyncButton(
        title: String(localized: "Connect to \(invite.displayLabel)"),
        loadingTitle: String(localized: "Please wait..."),
        isLoading: viewModel.isAccepting
      ) {
        Task { await viewModel.accept() }
      }

      declineButton(loading: viewModel.isDeclining) {
        Task { await viewModel.decline() }
      }
    }
  }
}

private struct InviteJoinLoginSection: View {
  let invite: InviteDetails
  @Bindable var viewModel: InviteJoinViewModel
  @FocusState private var focusedField: String?

  var body: some View {
    VStack(spacing: 16) {
      Text("Log in to connect your account.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)

      VStack(spacing: 12) {
        LoginFormField(
          label: String(localized: "Email"),
          placeholder: invite.email,
          icon: "envelope",
          text: .constant(invite.email),
          error: .constant(nil),
          isSecure: false,
          keyboardType: .emailAddress,
          textContentType: .emailAddress,
          onBlur: {}
        )
        .disabled(true)

        LoginFormField(
          label: String(localized: "Password"),
          placeholder: "Your password",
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
          Task { await viewModel.accept() }
        }
      }

      AsyncButton(
        title: String(localized: "Log in and connect"),
        loadingTitle: String(localized: "Please wait..."),
        isLoading: viewModel.isAccepting
      ) {
        Task { await viewModel.accept() }
      }

      declineButton(loading: viewModel.isDeclining) {
        Task { await viewModel.decline() }
      }
    }
    .keyboardFieldNavigation(focusedField: $focusedField, order: [FormFieldKey.password.rawValue])
  }
}

private struct InviteJoinSignupSection: View {
  let invite: InviteDetails
  @Bindable var viewModel: InviteJoinViewModel
  @Binding var presentedLegal: LegalDocument?
  @FocusState private var focusedField: String?

  var body: some View {
    VStack(spacing: 16) {
      Text("Create an account to connect.")
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)

      if let err = viewModel.signupError {
        ErrorBanner(message: err, onDismiss: { viewModel.signupError = nil })
      }

      VStack(spacing: 12) {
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
        .onSubmit { focusedField = FormFieldKey.password.rawValue }

        LoginFormField(
          label: String(localized: "Email"),
          placeholder: invite.email,
          icon: "envelope",
          text: .constant(invite.email),
          error: .constant(nil),
          isSecure: false,
          keyboardType: .emailAddress,
          textContentType: .emailAddress,
          onBlur: {}
        )
        .disabled(true)

        if invite.memberRole == .player {
          InviteJoinDateOfBirthField(viewModel: viewModel)
        }

        VStack(alignment: .leading, spacing: 4) {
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
            fieldID: FormFieldKey.password.rawValue
          )
          .onSubmit { focusedField = FormFieldKey.confirmPassword.rawValue }

          PasswordStrengthIndicator(password: viewModel.signupPassword)
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }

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
          fieldID: FormFieldKey.confirmPassword.rawValue,
          submitLabel: .done
        )
        .onSubmit { focusedField = nil }

        TermsCheckbox(
          isChecked: $viewModel.signupAgreeToTerms,
          onTermsPressed: { presentedLegal = .termsOfService },
          onPrivacyPressed: { presentedLegal = .privacyPolicy }
        )

        if viewModel.isMarketingOptInVisible {
          MarketingOptInCheckbox(isChecked: $viewModel.signupMarketingOptIn)
        }
      }

      AsyncButton(
        title: String(localized: "Create account and connect"),
        loadingTitle: String(localized: "Please wait..."),
        isLoading: viewModel.isAccepting
      ) {
        Task { await viewModel.signupAndConnect() }
      }

      declineButton(loading: viewModel.isDeclining) {
        Task { await viewModel.decline() }
      }
    }
    .keyboardFieldNavigation(
      focusedField: $focusedField,
      order: [FormFieldKey.firstName, .lastName, .password, .confirmPassword].map(\.rawValue)
    )
  }
}

private struct InviteJoinDateOfBirthField: View {
  @Bindable var viewModel: InviteJoinViewModel

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: "calendar")
          .foregroundStyle(Color.darkSlate)
          .accessibilityHidden(true)
        Text("Date of birth")
          .font(.brand(.subheadline, weight: .medium))
          .foregroundStyle(Color.darkSlate)
      }

      RequiredDateOfBirthField(date: $viewModel.signupDateOfBirth, accessibilityLabel: String(localized: "Date of birth"))

      Text("Recruiting Compass is for ages 13 and up. By entering a date of birth, you confirm you are 13 or older.")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondary)
    }
  }
}

private func declineButton(loading: Bool, action: @escaping () -> Void) -> some View {
  Button(role: .destructive, action: action) {
    Group {
      if loading {
        ProgressView().tint(Color.errorRed)
      } else {
        Text("Decline invitation")
      }
    }
    .frame(maxWidth: .infinity)
    .frame(minHeight: 44)
  }
  .buttonStyle(.bordered)
  .tint(Color.errorRed)
  .disabled(loading)
}
