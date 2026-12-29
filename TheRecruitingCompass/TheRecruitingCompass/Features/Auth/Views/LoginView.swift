import SwiftUI

struct LoginView: View {
  private enum ScrollAnchor { case signInButton }

  @State private var viewModel: LoginViewModel
  @State private var showForgotPassword = false
  @State private var showSignup = false
  @FocusState private var focusedField: String?
  @Environment(\.dismiss) var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.sizeCategory) var sizeCategory
  @Environment(\.horizontalSizeClass) private var sizeClass

  init(timeoutReason: String? = nil) {
    _viewModel = State(initialValue: LoginViewModel(timeoutReason: timeoutReason))
  }

  var body: some View {
    ZStack {
      Color.Brand.forest600
      .ignoresSafeArea()

      VStack(spacing: 0) {
        backButton

        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 20) {
              compassIcon
              bannerSection
              emailField
              passwordField
              rememberMeRow
              signInButton
                .id(LoginView.ScrollAnchor.signInButton)
              VStack(spacing: 0) {
                dividerSection
                signUpSection
              }
            }
            .padding(.horizontal, 32)
            .padding(.top, 16)
            .padding(.bottom, 32)
          }
          .scrollDismissesKeyboard(.interactively)
          .keyboardFieldNavigation(focusedField: $focusedField, order: fieldOrder.map(\.rawValue))
          .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            Motion.withMotion(Motion.reveal, reduceMotion: reduceMotion) {
              proxy.scrollTo(LoginView.ScrollAnchor.signInButton, anchor: .bottom)
            }
          }
        }
        .background(Color(uiColor: .systemBackground))
        .clipShape(.rect(cornerRadius: 16))
        .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
        .padding(24)

        Spacer()
      }
    }
    .navigationBarBackButtonHidden(true)
    // Attached at the body root, not on the nested buttons that trigger them — SwiftUI
    // ignores navigationDestination(isPresented:) buried deep inside ScrollView/HStack
    // content, silently breaking navigation.
    .navigationDestination(isPresented: $showForgotPassword) {
      ForgotPasswordView()
    }
    .navigationDestination(isPresented: $showSignup) {
      SignupView()
    }
  }

  private let fieldOrder: [FormFieldKey] = [.email, .password]

  private func signIn() {
    Task {
      await viewModel.login()
      if let field = viewModel.fieldErrors.firstInvalid(in: fieldOrder) { focusedField = field.rawValue }
    }
  }

  // MARK: - Sub-views

  @ViewBuilder
  private var backButton: some View {
    HStack {
      Button(action: { dismiss() }) {
        HStack(spacing: 4) {
          Image(systemName: "arrow.left")
            .font(.brand(.footnote, weight: .semibold))
            .accessibilityHidden(true)
          Text("Back to welcome")
            .font(.brand(.footnote, weight: .semibold))
        }
        .foregroundStyle(Color.darkSlate)
      }
      .buttonStyle(.tapTarget)
      .accessibilityLabel(String(localized: "Back to welcome screen"))
      .accessibilityHint("Returns to the login screen")
      Spacer()
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 4)
  }

  @ViewBuilder
  private var compassIcon: some View {
    Image("LogoStacked")
      .resizable()
      .scaledToFit()
      .aspectRatio(3.0 / 2.0, contentMode: .fit)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .scaleEffect(sizeCategory >= .extraLarge ? 1.08 : 1.0)
      .accessibilityHidden(true)
  }

  @ViewBuilder
  private var bannerSection: some View {
    if viewModel.showTimeoutBanner {
      TimeoutBanner()
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    if let error = viewModel.errorMessage {
      ErrorBanner(
        message: error,
        onDismiss: viewModel.dismissError
      )
      .transition(.opacity)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
    }
  }

  @ViewBuilder
  private var emailField: some View {
    LoginFormField(
      label: String(localized: "Email"),
      placeholder: "your.email@example.com",
      icon: "envelope",
      text: $viewModel.email,
      error: viewModel.errorBinding(for: .email),
      isSecure: false,
      keyboardType: .emailAddress,
      textContentType: .emailAddress,
      onBlur: viewModel.validateEmail,
      focusedField: $focusedField,
      fieldID: FormFieldKey.email.rawValue
    )
    .disabled(viewModel.isLoading)
    .onSubmit { focusedField = FormFieldKey.password.rawValue }
  }

  @ViewBuilder
  private var passwordField: some View {
    LoginFormField(
      label: String(localized: "Password"),
      placeholder: "Enter your password",
      icon: "lock",
      text: $viewModel.password,
      error: viewModel.errorBinding(for: .password),
      isSecure: true,
      keyboardType: .default,
      textContentType: .password,
      onBlur: viewModel.validatePassword,
      focusedField: $focusedField,
      fieldID: FormFieldKey.password.rawValue,
      submitLabel: .done
    )
    .disabled(viewModel.isLoading)
    .onSubmit {
      signIn()
    }
  }

  @ViewBuilder
  private var rememberMeRow: some View {
    HStack(spacing: 12) {
      Button(action: { viewModel.rememberMe.toggle() }) {
        HStack(spacing: 6) {
          Image(systemName: viewModel.rememberMe ? "checkmark.square.fill" : "square")
            .foregroundStyle(Color.accentPrimary)
            .accessibilityHidden(true)

          Text("Remember me")
            .font(.brand(.footnote))
            .foregroundStyle(Color.primary)
        }
      }
      .buttonStyle(.tapTarget)
      .accessibilityLabel(String(localized: "Remember me"))
      .accessibilityValue(viewModel.rememberMe ? "checked" : "unchecked")
      .accessibilityHint("Check to save your email for next login")

      Spacer()

      Button(action: { showForgotPassword = true }) {
        Text("Forgot password?")
          .font(.brand(.footnote))
          .foregroundStyle(Color.primary)
          .frame(minHeight: 44)
          .contentShape(Rectangle())
      }
      .accessibilityLabel(String(localized: "Forgot password"))
      .accessibilityHint("Opens password recovery screen")
    }
  }

  @ViewBuilder
  private var signInButton: some View {
    AsyncButton(
      title: String(localized: "Sign in"),
      loadingTitle: String(localized: "Signing in..."),
      isLoading: viewModel.isLoading,
      isDisabled: viewModel.isButtonDisabled,
      accessibilityLabelOverride: String(localized: "Sign in to account"),
      loadingAccessibilityLabel: String(localized: "Signing in"),
      accessibilityHint: String(localized: "Sign in with your email and password"),
      loadingAccessibilityHint: String(localized: "Please wait while we verify your credentials")
    ) {
      signIn()
    }
  }

  @ViewBuilder
  private var dividerSection: some View {
    Rectangle()
      .frame(height: 1)
      .foregroundStyle(Color(uiColor: .separator))
      .accessibilityHidden(true)
  }

  @ViewBuilder
  private var signUpSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("New to The Recruiting Compass?")
        .padding(.top, 12)
        .font(.brand(.footnote))
        .foregroundStyle(Color.secondary)

      HStack(spacing: 4) {
        Text("Don't have an account?")
          .font(.brand(.footnote))
          .foregroundStyle(Color.secondary)

        Button(action: { showSignup = true }) {
          HStack(spacing: 4) {
            Text("Create one now")
              .font(.brand(.footnote, weight: .semibold))
            Image(systemName: "arrow.right")
              .font(.brand(.caption, weight: .semibold))
              .accessibilityHidden(true)
          }
          .foregroundStyle(Color.accentPrimary)
          .frame(minHeight: 44)
          .contentShape(Rectangle())
        }
        .accessibilityLabel(String(localized: "Create account"))
        .accessibilityHint("Opens the account creation form")
      }
    }
  }
}

#Preview {
  NavigationStack {
    LoginView()
  }
  .environment(AuthManager.shared)
}
