import SwiftUI

/// Single-step parent onboarding: player details, saved directly, straight to dashboard — matches
/// production web (`pages/onboarding/parent.vue`, single step). Inviting the athlete happens later,
/// from the dashboard's ParentDayOneCard (InviteAthleteView), not as a blocking step here.
struct ParentOnboardingWizardView: View {
  @Bindable var viewModel: ParentOnboardingWizardViewModel
  var onDismiss: (() -> Void)?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private static let underAgeMessage =
    "Your athlete must be 13 or older to use Recruiting Compass. Athletes under 13 cannot create an account."

  var body: some View {
    NavigationStack {
      ZStack {
        Color.Brand.forest600
          .ignoresSafeArea()

        VStack(spacing: 0) {
          ScrollView {
            playerDetailsStep
              .padding(FamilyConstants.Spacing.medium)
            if dynamicTypeSize.isAccessibilitySize { footer }
          }
          // Pinned, the footer would leave the form almost no room at the largest text sizes.
          if !dynamicTypeSize.isAccessibilitySize { footer }
        }
        .background(Color.white.opacity(0.95))
        .clipShape(.rect(cornerRadius: 16))
        .colorScheme(.light)
        .padding(.horizontal, 24)
        .padding(.vertical, 24)
      }
      .navigationTitle("Welcome")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") {
            onDismiss?()
          }
        }
      }
      .onAppear { viewModel.trackOnboardingStarted() }
      .onChange(of: viewModel.missingDetailsMessage) { _, message in
        if let message { AccessibilityNotification.Announcement(message).post() }
      }
      .onChange(of: viewModel.isPlayerUnderAge) { _, isUnderAge in
        if isUnderAge { AccessibilityNotification.Announcement(Self.underAgeMessage).post() }
      }
      .onChange(of: viewModel.didComplete) { _, completed in
        if completed {
          onDismiss?()
        }
      }
    }
  }

  @ViewBuilder
  private var playerDetailsStep: some View {
    VStack(alignment: .leading, spacing: FamilyConstants.Spacing.medium) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Welcome to The Recruiting Compass")
          .font(.brand(.title2, weight: .semibold))
        Text("Tell us about your athlete")
          .font(.brand(.headline))
        Text("We'll pre-fill their profile so they can hit the ground running. Name is optional.")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
      }

      VStack(alignment: .leading, spacing: FamilyConstants.Spacing.small) {
        Text("Athlete's first name (optional)")
          .font(.brand(.subheadline, weight: .medium))
        TextField("First name", text: $viewModel.playerFirstName)
          .textContentType(.givenName)
          .accessibilityLabel(String(localized: "Athlete first name"))
          .formFieldStyle()

        Text("Athlete's date of birth")
          .font(.brand(.subheadline, weight: .medium))
        RequiredDateOfBirthField(
          date: $viewModel.playerDateOfBirth, accessibilityLabel: String(localized: "Athlete date of birth"))

        if viewModel.isPlayerUnderAge {
          Text(Self.underAgeMessage)
            .font(.brand(.caption))
            .foregroundStyle(Color.errorRed)
        }
        Text("Recruiting Compass is for ages 13 and up. By entering a date of birth, you confirm the athlete is 13 or older.")
          .font(.brand(.caption))
          .foregroundStyle(Color.secondary)

        Text("Graduation year")
          .font(.brand(.subheadline, weight: .medium))
        Picker("Graduation year", selection: Binding(
          get: { viewModel.playerGraduationYear.map { String($0) } ?? "" },
          set: { viewModel.playerGraduationYear = Int($0) }
        )) {
          Text("Select year").tag("")
          ForEach(viewModel.graduationYears, id: \.self) { year in
            Text(String(year)).tag(String(year))
          }
        }
        .pickerStyle(.menu)
        .accessibilityLabel(String(localized: "Athlete graduation year"))

        Text("Primary sport")
          .font(.brand(.subheadline, weight: .medium))
        Picker("Sport", selection: $viewModel.playerSport) {
          Text("Select sport").tag("")
          ForEach(viewModel.sports, id: \.self) { sport in
            Text(sport).tag(sport)
          }
        }
        .pickerStyle(.menu)
        .accessibilityLabel(String(localized: "Athlete sport"))
        .onChange(of: viewModel.playerSport) { _, _ in
          viewModel.onSportChange()
        }

        if !viewModel.playerSport.isEmpty {
          Text("Position (optional)")
            .font(.brand(.subheadline, weight: .medium))
          Picker("Position", selection: $viewModel.playerPosition) {
            Text("Select position").tag("")
            ForEach(viewModel.positionsForSport, id: \.self) { pos in
              Text(pos).tag(pos)
            }
          }
          .pickerStyle(.menu)
          .accessibilityLabel(String(localized: "Athlete position"))
        }
      }
    }
  }

  @ViewBuilder
  private var footer: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let message = viewModel.errorMessage {
        Text(message)
          .foregroundStyle(Color.errorRed)
          .padding(.bottom, 8)
      }
      if let message = viewModel.missingDetailsMessage {
        Text(message)
          .foregroundStyle(Color.darkSlate)
          .accessibilityIdentifier("parentSetupMissing")
      }
      navigationButtons
    }
    .font(.brand(.caption))
    .padding(FamilyConstants.Spacing.medium)
  }

  @ViewBuilder
  private var navigationButtons: some View {
    HStack {
      Spacer()
      Button {
        Task { await viewModel.finishOnboarding() }
      } label: {
        if viewModel.isLoading {
          ProgressView().tint(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        } else {
          Text("Get started")
            .font(.brand(.callout, weight: .semibold))
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
      }
      .foregroundStyle(.white)
      .background(Color.accentFill)
      .clipShape(.rect(cornerRadius: 8))
      .opacity(viewModel.isPlayerDetailsValid && !viewModel.isLoading ? 1 : 0.5)
      .disabled(!viewModel.isPlayerDetailsValid || viewModel.isLoading)
      .accessibilityLabel(String(localized: "Get started"))
    }
    .padding(.top, FamilyConstants.Spacing.small)
  }
}

/// Matches LoginFormField's input styling so the wizard reads as part of the signup family.
private extension View {
  func formFieldStyle() -> some View {
    padding(12)
      .background(Color(uiColor: .secondarySystemBackground))
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(Color(uiColor: .separator), lineWidth: 1)
      )
      .clipShape(.rect(cornerRadius: 8))
  }
}
