import SwiftUI

/// Shown on a parent's dashboard while an athlete in their family is waiting to be confirmed. Deliberately not
/// dismissible: the athlete stays locked until a parent confirms.
struct AthleteConfirmationBanner: View {
  @Bindable var viewModel: AthleteConfirmationViewModel

  var body: some View {
    // Always in the tree, even when empty, so the form's sheet has a stable place to hang.
    VStack(spacing: 0) {
      if let message = viewModel.confirmedMessage {
        confirmed(message)
      }
      if !viewModel.athletes.isEmpty {
        prompt
      }
    }
    .sheet(item: $viewModel.selected) { athlete in
      AthleteConfirmationForm(viewModel: viewModel, athlete: athlete)
    }
  }

  private func confirmed(_ message: String) -> some View {
    HStack(spacing: 8) {
      Image(systemName: "checkmark.circle.fill")
        .foregroundStyle(Color.successGreen)
        .accessibilityHidden(true)
      Text(message)
        .font(.brand(.subheadline, weight: .semibold))
        .frame(maxWidth: .infinity, alignment: .leading)
      Button {
        viewModel.dismissConfirmedMessage()
      } label: {
        Image(systemName: "xmark")
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.tapTarget)
      .accessibilityLabel("Dismiss")
    }
    .padding(12)
    .background(Color.successGreen.opacity(0.12))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .padding(.horizontal)
    .padding(.top, 8)
  }

  @ViewBuilder
  private var prompt: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Image(systemName: "person.badge.shield.checkmark")
          .foregroundStyle(.orange)
          .accessibilityHidden(true)
        Text("Confirm your athlete's account")
          .font(.brand(.subheadline, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
      }

      Text("""
        Athletes under 18 need a parent or guardian's confirmation to message college coaches or publish a \
        recruiting profile. Confirm now.
        """)
        .font(.brand(.caption))

      if viewModel.emailVerified {
        athleteButtons
      } else {
        verifyEmail
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.orange.opacity(0.12))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .padding(.horizontal)
    .padding(.top, 8)
  }

  @ViewBuilder
  private var athleteButtons: some View {
    ForEach(viewModel.athletes) { athlete in
      Button {
        viewModel.selected = athlete
      } label: {
        Text("Confirm \(AthleteConfirmationViewModel.name(of: athlete))'s account")
          .font(.brand(.subheadline, weight: .semibold))
          .frame(maxWidth: .infinity, minHeight: TapTargetButtonStyle.minimum)
      }
      .buttonStyle(.borderedProminent)
      .tint(Color.accentFill)
    }
  }

  @ViewBuilder
  private var verifyEmail: some View {
    Text(viewModel.verifyPrompt)
      .font(.brand(.caption, weight: .semibold))

    Button {
      Task { await viewModel.resendVerificationEmail() }
    } label: {
      Text(viewModel.resendState == .sending ? "Sending…" : "Resend email")
        .font(.brand(.caption, weight: .semibold))
    }
    .buttonStyle(.tapTarget)
    .disabled(viewModel.resendState == .sending)

    switch viewModel.resendState {
    case .sent:
      Text(AthleteConfirmationViewModel.resendSentMessage)
        .font(.brand(.caption, weight: .medium))
        .foregroundStyle(Color.accentPrimary)
    case .failed:
      Text(AthleteConfirmationViewModel.resendFailedMessage)
        .font(.brand(.caption, weight: .medium))
        .foregroundStyle(Color.errorRed)
    case .idle, .sending:
      EmptyView()
    }
  }
}

/// Puts the confirmation prompt at the top of scrolling content: with several athletes at large text sizes it would
/// not fit in a fixed banner.
///
/// It loads for whoever is signed in, clearing the last account's on sign-out or switch, and again when the app
/// returns, as the parent may be back from the verification link.
struct AthleteConfirmationHeaded<Content: View>: View {
  let viewModel: AthleteConfirmationViewModel
  let emailBanner: EmailVerificationBannerViewModel
  @ViewBuilder let content: Content

  var body: some View {
    VStack(spacing: 0) {
      AthleteConfirmationBanner(viewModel: viewModel)
      content
    }
    .task(id: viewModel.parentAccountId) { await viewModel.load() }
    .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
      Task { await viewModel.load() }
      Task { await emailBanner.refresh() }
    }
  }
}

/// The agreement for one athlete. A sheet rather than inline, so the whole statement can be read at any text size.
struct AthleteConfirmationForm: View {
  @Bindable var viewModel: AthleteConfirmationViewModel
  let athlete: UnconfirmedAthlete

  private var name: String { AthleteConfirmationViewModel.name(of: athlete) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Confirm \(name)'s account")
          .font(.brand(.title3, weight: .semibold))
          .accessibilityAddTraits(.isHeader)

        GuardianConsentView(athleteName: name, isAccepted: $viewModel.consentAccepted, error: viewModel.consentError)

        if let errorMessage = viewModel.errorMessage {
          Text(errorMessage)
            .font(.brand(.subheadline))
            .foregroundStyle(Color.errorRed)
        }

        Button {
          Task { await viewModel.confirm() }
        } label: {
          Text(viewModel.isSubmitting ? "Confirming…" : "Confirm account")
            .font(.brand(.body, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: TapTargetButtonStyle.minimum)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.accentFill)
        .disabled(viewModel.isSubmitting)

        Button {
          viewModel.selected = nil
        } label: {
          Text("Cancel")
            .font(.brand(.body))
            .frame(maxWidth: .infinity, minHeight: TapTargetButtonStyle.minimum)
        }
        .buttonStyle(.bordered)
        .disabled(viewModel.isSubmitting)
      }
      .padding()
    }
    .interactiveDismissDisabled(viewModel.isSubmitting)
  }
}
