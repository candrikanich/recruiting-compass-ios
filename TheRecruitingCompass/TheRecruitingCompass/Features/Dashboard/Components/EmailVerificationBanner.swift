import SwiftUI

/// Dismissible banner shown on the dashboard while the account's email isn't
/// verified yet. Mirrors web's `EmailVerificationBanner.vue` — non-blocking
/// (verification is a background step, not a login gate; see PR #167/#826),
/// unlike `GuardianPendingBanner` which deliberately can't be dismissed.
struct EmailVerificationBanner: View {
  @Bindable var viewModel: EmailVerificationBannerViewModel
  /// The athlete's guardian lookup; the banner yields to the guardian banner while consent is pending or loading.
  /// The view stays in the tree either way so its verification refresh keeps running.
  var guardian: GuardianStatusViewModel?
  /// True while the parent's athlete confirmation prompt is asking them to verify.
  var confirmationAsksToVerify = false

  var isShown: Bool {
    viewModel.isVisible(guardian: guardian, confirmationAsksToVerify: confirmationAsksToVerify)
  }

  var body: some View {
    Group {
      if isShown {
        content
      }
    }
    .task { await viewModel.refresh() }
  }

  @ViewBuilder
  private var content: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: "envelope.badge")
          .foregroundStyle(.orange)
          .accessibilityHidden(true)
        Text("Please verify your email address")
          .font(.brand(.subheadline, weight: .semibold))
        Spacer()
        Button(action: { viewModel.isDismissed = true }) {
          Image(systemName: "xmark")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.tapTarget)
        .accessibilityLabel("Dismiss")
      }

      Text("Check your inbox for a verification link — some features may be limited until it's confirmed.")
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      if let resendMessage = viewModel.resendMessage {
        Text(resendMessage)
          .font(.brand(.caption, weight: .medium))
          .foregroundStyle(viewModel.resendFailed ? Color.errorRed : Color.accentPrimary)
      }

      Button(action: { Task { await viewModel.resend() } }) {
        if viewModel.isResending {
          ProgressView().controlSize(.small)
        } else {
          Text("Resend email")
            .font(.brand(.caption, weight: .semibold))
        }
      }
      .buttonStyle(.tapTarget)
      .disabled(viewModel.isResending)
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.orange.opacity(0.12))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .padding(.horizontal)
    .padding(.top, 8)
  }
}
