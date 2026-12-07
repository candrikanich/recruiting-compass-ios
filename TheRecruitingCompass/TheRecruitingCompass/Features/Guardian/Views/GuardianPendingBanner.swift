import SwiftUI

/// Non-dismissible banner shown on the dashboard while a self-signed-up
/// 13-17 player's guardian hasn't confirmed yet. Mirrors web's
/// `GuardianPendingBanner.vue` — deliberately no way to hide it, since the
/// pending confirmation gates real functionality (coach messaging, profile
/// publishing).
struct GuardianPendingBanner: View {
  @Bindable var viewModel: GuardianStatusViewModel

  var body: some View {
    Group {
      if viewModel.isPending {
        content
      }
    }
    .task { await viewModel.refresh() }
  }

  @ViewBuilder
  private var content: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: viewModel.needsGuardianInvite ? "person.2" : "clock.badge.exclamationmark")
          .foregroundStyle(.orange)
          .accessibilityHidden(true)
        Text(viewModel.needsGuardianInvite ? "Invite a parent or guardian" : "Waiting on your guardian")
          .font(.brand(.subheadline, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
      }

      Text(explanation)
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      if let resendMessage = viewModel.resendMessage {
        Text(resendMessage)
          .font(.brand(.caption, weight: .medium))
          .foregroundStyle(viewModel.resendMessageIsError ? Color.errorRed : Color.accentPrimary)
      }

      if viewModel.needsGuardianInvite || viewModel.isChangingEmail {
        emailForm
      } else {
        pendingActions
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.orange.opacity(0.12))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .padding(.horizontal)
    .padding(.top, 8)
  }

  private var explanation: String {
    if viewModel.needsGuardianInvite {
      return "Messaging coaches and sharing your profile unlock once they confirm."
    }
    if let masked = viewModel.status?.guardianEmailMasked {
      return "We emailed \(masked) to confirm your account. Sending messages to coaches and publishing your "
        + "profile stay locked until they do."
    }
    return "We emailed your guardian a confirmation link. Sending messages to coaches and publishing your "
      + "profile stay locked until they confirm."
  }

  @ViewBuilder
  private var pendingActions: some View {
    HStack(spacing: 16) {
      Button {
        Task { await viewModel.resend() }
      } label: {
        if viewModel.isResending {
          ProgressView().controlSize(.small)
        } else {
          Text("Resend email").font(.brand(.caption, weight: .semibold))
        }
      }
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(Rectangle())
      .disabled(viewModel.isResending)

      Button("Change email") { viewModel.beginChangingEmail() }
        .font(.brand(.caption, weight: .semibold))
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
  }

  @ViewBuilder
  private var emailForm: some View {
    VStack(alignment: .leading, spacing: 8) {
      TextField("Parent or guardian email", text: $viewModel.emailInput)
        .textContentType(.emailAddress)
        .keyboardType(.emailAddress)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .textFieldStyle(.roundedBorder)
        .frame(minHeight: 44)
      HStack(spacing: 16) {
        Button {
          Task { await viewModel.sendToEnteredEmail() }
        } label: {
          if viewModel.isResending {
            ProgressView().controlSize(.small)
          } else {
            Text(viewModel.needsGuardianInvite ? "Send invite" : "Send").font(.brand(.caption, weight: .semibold))
          }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
        .disabled(!viewModel.canSendEnteredEmail)

        if viewModel.isChangingEmail {
          Button("Cancel") { viewModel.cancelChangingEmail() }
            .font(.brand(.caption))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
      }
    }
  }
}
