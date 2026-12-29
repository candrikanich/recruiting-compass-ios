import SwiftUI

struct SignupView: View {
  @State private var viewModel = SignupViewModel()
  @State private var presentedLegal: LegalDocument?
  @State private var navigateToLogin = false
  @Environment(\.dismiss) var dismiss
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    ZStack {
      Color.Brand.forest600
      .ignoresSafeArea()

      VStack(spacing: 0) {
        SignupBackButtonView(onBack: { dismiss() })

        ScrollView {
          if !viewModel.showForm {
            SignupRoleSelectionView(viewModel: viewModel)
          } else {
            SignupFormView(
              viewModel: viewModel,
              presentedLegal: $presentedLegal,
              onSignIn: { navigateToLogin = true }
            )
          }
        }
        // Disable immediate dismissal during UI testing so typeText can deliver
        // all characters before the indicator layout change causes a micro-scroll.
        .scrollDismissesKeyboard(
          ProcessInfo.processInfo.arguments.contains("--uitesting") ? .never : .immediately
        )
        .background(Color.white.opacity(0.95))
        .clipShape(.rect(cornerRadius: 16))
        .colorScheme(.light)
        .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 24)
        // The card is a fixed light surface (Color.white above) that never adapts to
        // Dark Mode, but adaptive colors inside it (LoginFormField's
        // secondarySystemBackground/.primary) still followed the system appearance —
        // rendering black-on-white input fields. Pin the card's content to light.
        .environment(\.colorScheme, .light)

        Spacer()
      }
    }
    .navigationBarBackButtonHidden(true)
    .sheet(isPresented: $viewModel.shouldNavigateToVerifyEmail) {
      NavigationStack {
        EmailVerificationView(
          draftedPrimarySport: viewModel.draftedPrimarySport,
          draftedGraduationYear: viewModel.draftedGraduationYear
        )
      }
    }
    .sheet(item: $presentedLegal) { doc in
      doc.view
    }
    .navigationDestination(isPresented: $navigateToLogin) {
      LoginView()
    }
  }
}

// MARK: - Back Button

private struct SignupBackButtonView: View {
  let onBack: () -> Void

  var body: some View {
    HStack {
      Button(action: onBack) {
        HStack(spacing: 4) {
          Image(systemName: "arrow.left")
            .font(.brand(.footnote, weight: .semibold))
            .accessibilityHidden(true)
          Text("Back")
            .font(.brand(.footnote, weight: .semibold))
        }
        .foregroundStyle(.white)
      }
      .buttonStyle(.tapTarget)
      .accessibilityLabel(String(localized: "Back to welcome screen"))
      Spacer()
    }
    .padding(.horizontal, 24)
    .padding(.vertical, 4)
  }
}

// MARK: - Role Selection Step

private struct SignupRoleSelectionView: View {
  @Bindable var viewModel: SignupViewModel
  @Environment(\.sizeCategory) var sizeCategory

  var body: some View {
    VStack(spacing: 24) {
      Image("LogoStacked")
        .resizable()
        .scaledToFit()
        .aspectRatio(3.0 / 2.0, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .scaleEffect(sizeCategory >= .extraLarge ? 1.08 : 1.0)
        .accessibilityHidden(true)

      Text("Who's signing up?")
        .font(.brand(.title3, weight: .semibold))
        .foregroundStyle(Color.darkSlate)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)

      ForEach(UserRole.allCases, id: \.self) { role in
        RoleSelectionCard(
          role: role,
          isSelected: viewModel.selectedRole == role,
          action: { viewModel.selectRole(role) }
        )
      }
    }
    .padding(32)
  }
}

// MARK: - Signup Form Step

private struct SignupFormView: View {
  @Bindable var viewModel: SignupViewModel
  @Binding var presentedLegal: LegalDocument?
  let onSignIn: () -> Void
  @FocusState private var focusedField: String?

  /// Visible text fields in on-screen order, gated by the same conditionals as `body` — drives
  /// keyboard "next" chaining so it skips fields the current role/minor-status hides.
  private var fieldOrder: [FormFieldKey] {
    var ids: [FormFieldKey] = [.firstName, .lastName, .email]
    if viewModel.selectedRole == .player {
      ids.append(.zipCode)
    }
    if viewModel.isMinorSignup {
      ids.append(.guardianEmail)
    }
    ids.append(contentsOf: [.password, .confirmPassword])
    if viewModel.selectedRole?.requiresFamilyCode == true {
      ids.append(.familyCode)
    }
    return ids
  }

  private func advanceFocus(from field: FormFieldKey) {
    guard let index = fieldOrder.firstIndex(of: field) else {
      focusedField = nil
      return
    }
    let nextIndex = index + 1
    focusedField = nextIndex < fieldOrder.count ? fieldOrder[nextIndex].rawValue : nil
  }

  private func submit() {
    Task {
      await viewModel.signup()
      guard viewModel.submitWasBlocked, let blocker = viewModel.submitBlocker else { return }
      if let field = viewModel.fieldErrors.firstInvalid(in: fieldOrder) {
        focusedField = field.rawValue
      }
      AccessibilityNotification.Announcement(blocker).post()
    }
  }

  var body: some View {
    VStack(spacing: 24) {
      SignupRoleHeaderView(viewModel: viewModel)
      SignupErrorBannerView(viewModel: viewModel)
      SignupFirstNameFieldView(
        viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus,
        isLastField: fieldOrder.last == .firstName
      )
      SignupLastNameFieldView(
        viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus,
        isLastField: fieldOrder.last == .lastName
      )
      SignupEmailFieldView(
        viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus,
        isLastField: fieldOrder.last == .email
      )
      if viewModel.selectedRole == .player {
        SignupDateOfBirthFieldView(viewModel: viewModel)
        SignupPlayerDetailsFieldsView(
          viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus,
          isLastField: fieldOrder.last == .zipCode
        )
      }
      if viewModel.isMinorSignup {
        SignupGuardianEmailFieldView(
          viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus,
          isLastField: fieldOrder.last == .guardianEmail
        )
      }
      SignupPasswordSectionView(
        viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus,
        isLastField: fieldOrder.last == .password
      )
      SignupConfirmPasswordFieldView(
        viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus,
        isLastField: fieldOrder.last == .confirmPassword
      )
      SignupFamilyCodeFieldView(viewModel: viewModel, focusedField: $focusedField, onAdvance: advanceFocus)
      SignupTermsSectionView(viewModel: viewModel, presentedLegal: $presentedLegal)
      SignupCreateAccountButtonView(viewModel: viewModel, onSubmit: submit)
      SignupSignInSectionView(onSignIn: onSignIn)
    }
    .padding(32)
    .keyboardFieldNavigation(focusedField: $focusedField, order: fieldOrder.map(\.rawValue))
  }
}

// MARK: - Form Sub-views

private struct SignupRoleHeaderView: View {
  @Bindable var viewModel: SignupViewModel

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Button(action: { viewModel.backToRoleSelection() }) {
          HStack(spacing: 4) {
            Image(systemName: "arrow.left")
              .font(.brand(.caption, weight: .semibold))
              .accessibilityHidden(true)
            Text("Change role")
              .font(.brand(.caption))
          }
          .foregroundStyle(Color.accentPrimary)
        }
        .buttonStyle(.tapTarget)
        .accessibilityLabel(String(localized: "Change role selection"))
        .accessibilityHint("Return to role selection screen")

        Spacer()

        if let role = viewModel.selectedRole {
          HStack(spacing: 6) {
            Image(systemName: role.icon)
              .font(.brand(.footnote))
              .accessibilityHidden(true)
            Text(role.displayName)
              .font(.brand(.footnote, weight: .semibold))
          }
          .foregroundStyle(Color.accentPrimary)
        }
      }
      .frame(minHeight: 44)
    }
  }
}

private struct SignupErrorBannerView: View {
  @Bindable var viewModel: SignupViewModel

  var body: some View {
    if let error = viewModel.errorMessage {
      ErrorBanner(
        message: error,
        onDismiss: viewModel.dismissError
      )
      .transition(.opacity)
    }
  }
}

private struct SignupFirstNameFieldView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void
  let isLastField: Bool

  var body: some View {
    LoginFormField(
      label: String(localized: "First name"),
      placeholder: "John",
      icon: "person",
      text: $viewModel.firstName,
      error: viewModel.errorBinding(for: .firstName),
      isSecure: false,
      keyboardType: .default,
      textContentType: .givenName,
      capitalization: .words,
      onBlur: viewModel.validateFirstName,
      focusedField: focusedField,
      fieldID: FormFieldKey.firstName.rawValue,
      submitLabel: isLastField ? .done : .next
    )
    .onSubmit { onAdvance(.firstName) }
  }
}

private struct SignupLastNameFieldView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void
  let isLastField: Bool

  var body: some View {
    LoginFormField(
      label: String(localized: "Last name"),
      placeholder: "Smith",
      icon: "person",
      text: $viewModel.lastName,
      error: viewModel.errorBinding(for: .lastName),
      isSecure: false,
      keyboardType: .default,
      textContentType: .familyName,
      capitalization: .words,
      onBlur: viewModel.validateLastName,
      focusedField: focusedField,
      fieldID: FormFieldKey.lastName.rawValue,
      submitLabel: isLastField ? .done : .next
    )
    .onSubmit { onAdvance(.lastName) }
  }
}

private struct SignupDateOfBirthFieldView: View {
  @Bindable var viewModel: SignupViewModel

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

      RequiredDateOfBirthField(date: $viewModel.dateOfBirth, accessibilityLabel: String(localized: "Date of birth"))
      .onChange(of: viewModel.dateOfBirth) { _, _ in
        viewModel.validateDateOfBirth()
      }

      Text("Recruiting Compass is for ages 13 and up. By entering a date of birth, you confirm you are 13 or older.")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondary)

      if let error = viewModel.fieldErrors[.dateOfBirth] {
        Text(error)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
      }

    }
  }
}

/// Onboarding step 1, captured on the signup form itself so a confirming player isn't
/// re-asked. Carried as `pending_*` auth metadata; flushed by `AccountProvisioning`.
private struct SignupPlayerDetailsFieldsView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void
  let isLastField: Bool

  private var showGenderField: Bool {
    SportGenderMap.gender(for: viewModel.primarySport) == .neutral
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: "sportscourt")
          .foregroundStyle(Color.darkSlate)
          .accessibilityHidden(true)
        Text("Primary sport")
          .font(.brand(.subheadline, weight: .medium))
          .foregroundStyle(Color.darkSlate)
      }
      Picker(String(localized: "Primary sport"), selection: $viewModel.primarySport) {
        Text("Select a sport").tag("")
        ForEach(OnboardingConstants.commonSports, id: \.self) { sport in
          Text(sport).tag(sport)
        }
      }
      .pickerStyle(.menu)
      if let error = viewModel.fieldErrors[.primarySport] {
        Text(error)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
      }
    }
    .padding(.top, 8)

    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: "graduationcap")
          .foregroundStyle(Color.darkSlate)
          .accessibilityHidden(true)
        Text("Graduation year")
          .font(.brand(.subheadline, weight: .medium))
          .foregroundStyle(Color.darkSlate)
      }
      Picker(String(localized: "Graduation year"), selection: $viewModel.graduationYear) {
        Text("Select a year").tag(Int?.none)
        ForEach(OnboardingConstants.graduationYears, id: \.self) { year in
          Text(String(year)).tag(Int?.some(year))
        }
      }
      .pickerStyle(.menu)
      if let error = viewModel.fieldErrors[.graduationYear] {
        Text(error)
          .font(.brand(.caption))
          .foregroundStyle(Color.errorRed)
      }
    }

    if showGenderField {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 8) {
          Image(systemName: "person.crop.circle")
            .foregroundStyle(Color.darkSlate)
            .accessibilityHidden(true)
          Text("Gender (optional)")
            .font(.brand(.subheadline, weight: .medium))
            .foregroundStyle(Color.darkSlate)
        }
        Picker(String(localized: "Gender"), selection: $viewModel.gender) {
          Text("Select gender").tag("")
          ForEach(Gender.allCases, id: \.self) { gender in
            Text(gender.displayName).tag(gender.rawValue)
          }
        }
        .pickerStyle(.menu)
      }
    }

    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: "mappin.and.ellipse")
          .foregroundStyle(Color.darkSlate)
          .accessibilityHidden(true)
        Text("Zip code (optional)")
          .font(.brand(.subheadline, weight: .medium))
          .foregroundStyle(Color.darkSlate)
      }
      LoginFormField(
        label: String(localized: "Zip code (optional)"),
        placeholder: "12345",
        icon: "mappin.and.ellipse",
        text: $viewModel.zipCode,
        error: viewModel.errorBinding(for: .zipCode),
        isSecure: false,
        keyboardType: .numberPad,
        textContentType: .postalCode,
        onBlur: viewModel.validateZipCode,
        focusedField: focusedField,
        fieldID: FormFieldKey.zipCode.rawValue,
        submitLabel: isLastField ? .done : .next
      )
      .onSubmit { onAdvance(.zipCode) }
      .onChange(of: viewModel.zipCode) { _, newValue in
        viewModel.zipCode = String(newValue.prefix(5))
      }
    }
  }
}

private struct SignupGuardianEmailFieldView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void
  let isLastField: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      LoginFormField(
        label: String(localized: "Parent/guardian email (optional)"),
        placeholder: "parent@example.com",
        icon: "envelope.badge.person.crop",
        text: $viewModel.guardianEmail,
        error: viewModel.errorBinding(for: .guardianEmail),
        isSecure: false,
        keyboardType: .emailAddress,
        textContentType: .emailAddress,
        onBlur: viewModel.validateGuardianEmail,
        focusedField: focusedField,
        fieldID: FormFieldKey.guardianEmail.rawValue,
        submitLabel: isLastField ? .done : .next
      )
      .onSubmit { onAdvance(.guardianEmail) }

      Text("Add a parent or guardian now, or invite one later from Home. We'll email them a link — you can start using the app right away, but sending messages to coaches and publishing your profile stay locked until they confirm.")
        .font(.brand(.caption))
        .foregroundStyle(Color.secondary)
    }
  }
}

private struct SignupEmailFieldView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void
  let isLastField: Bool

  var body: some View {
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
      focusedField: focusedField,
      fieldID: FormFieldKey.email.rawValue,
      submitLabel: isLastField ? .done : .next
    )
    .onSubmit { onAdvance(.email) }
  }
}

private struct SignupPasswordSectionView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void
  let isLastField: Bool

  // Suppress iOS "Use Strong Password?" sheet during UI testing.
  // Setting textContentType: nil doesn't help — iOS infers .newPassword from two
  // adjacent SecureFields. .oneTimeCode overrides the inference and disables the
  // sheet so XCUITest's typeText can deliver all characters uninterrupted.
  private var passwordTextContentType: UITextContentType? {
    ProcessInfo.processInfo.arguments.contains("--uitesting") ? .oneTimeCode : .newPassword
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      LoginFormField(
        label: String(localized: "Password"),
        placeholder: "Create a strong password",
        icon: "lock",
        text: $viewModel.password,
        error: viewModel.errorBinding(for: .password),
        isSecure: true,
        keyboardType: .default,
        textContentType: passwordTextContentType,
        onBlur: viewModel.validatePassword,
        focusedField: focusedField,
        fieldID: FormFieldKey.password.rawValue,
        submitLabel: isLastField ? .done : .next
      )
      .onSubmit { onAdvance(.password) }

      PasswordStrengthIndicator(password: viewModel.password)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
  }
}

private struct SignupConfirmPasswordFieldView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void
  let isLastField: Bool

  private var passwordTextContentType: UITextContentType? {
    ProcessInfo.processInfo.arguments.contains("--uitesting") ? .oneTimeCode : .newPassword
  }

  var body: some View {
    LoginFormField(
      label: String(localized: "Confirm password"),
      placeholder: "Re-enter your password",
      icon: "lock.fill",
      text: $viewModel.confirmPassword,
      error: viewModel.errorBinding(for: .confirmPassword),
      isSecure: true,
      keyboardType: .default,
      textContentType: passwordTextContentType,
      onBlur: viewModel.validateConfirmPassword,
      focusedField: focusedField,
      fieldID: FormFieldKey.confirmPassword.rawValue,
      submitLabel: isLastField ? .done : .next
    )
    .onSubmit { onAdvance(.confirmPassword) }
  }
}

private struct SignupFamilyCodeFieldView: View {
  @Bindable var viewModel: SignupViewModel
  var focusedField: FocusState<String?>.Binding
  let onAdvance: (FormFieldKey) -> Void

  var body: some View {
    if viewModel.selectedRole?.requiresFamilyCode == true {
      LoginFormField(
        label: String(localized: "Family Code (optional)"),
        placeholder: "FAM-XXXXXX",
        icon: "person.2",
        text: $viewModel.familyCode,
        error: viewModel.errorBinding(for: .familyCode),
        isSecure: false,
        keyboardType: .default,
        onBlur: viewModel.validateFamilyCode,
        focusedField: focusedField,
        fieldID: FormFieldKey.familyCode.rawValue,
        submitLabel: .done
      )
      .onSubmit { onAdvance(.familyCode) }
    }
  }
}

private struct SignupTermsSectionView: View {
  @Bindable var viewModel: SignupViewModel
  @Binding var presentedLegal: LegalDocument?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      TermsCheckbox(
        isChecked: $viewModel.termsAccepted,
        onTermsPressed: { presentedLegal = .termsOfService },
        onPrivacyPressed: { presentedLegal = .privacyPolicy }
      )

      if viewModel.isMarketingOptInVisible {
        MarketingOptInCheckbox(isChecked: $viewModel.marketingOptIn)
      }
    }
  }
}

private struct SignupCreateAccountButtonView: View {
  @Bindable var viewModel: SignupViewModel
  let onSubmit: () -> Void

  var body: some View {
    if let blocker = viewModel.submitBlocker {
      Text(blocker)
        .font(.brand(.footnote))
        .foregroundStyle(viewModel.submitWasBlocked ? Color.errorRed : Color.darkSlate)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("signupBlocker")
    }
    Button(action: onSubmit) {
      HStack {
        Text(viewModel.isLoading ? String(localized: "Creating Account...") : String(localized: "Create account"))
          .font(.brand(.callout, weight: .semibold))

        if viewModel.isLoading {
          ProgressView()
            .tint(.white)
            .accessibilityLabel(String(localized: "Creating account"))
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
    .accessibilityLabel(viewModel.isLoading ? String(localized: "Creating account, please wait") : String(localized: "Create account"))
    .accessibilityHint(viewModel.submitBlocker ?? String(localized: "Double tap to create your account"))
  }
}

private struct SignupSignInSectionView: View {
  let onSignIn: () -> Void

  var body: some View {
    HStack {
      Text("Already have an account?")
        .font(.brand(.footnote))
        .foregroundStyle(Color.tertiaryText)

      Button(action: onSignIn) {
        HStack(spacing: 4) {
          Text("Sign in")
            .font(.brand(.footnote, weight: .semibold))
          Image(systemName: "arrow.right")
            .font(.brand(.caption, weight: .semibold))
            .accessibilityHidden(true)
        }
        .foregroundStyle(Color.accentPrimary)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
      }
      .accessibilityLabel(String(localized: "Sign in to existing account"))
      .accessibilityHint("Navigate to login screen")
    }
  }
}

// MARK: - Preview

#Preview {
  NavigationStack {
    SignupView()
  }
  .environment(AuthManager.shared)
}
