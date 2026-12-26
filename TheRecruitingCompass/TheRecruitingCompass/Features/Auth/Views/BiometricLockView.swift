import LocalAuthentication
import SwiftUI

struct BiometricLockView: View {
  let authManager: AuthManager
  var biometry = LABiometryType.current
  @State private var isSigningOut = false
  @State private var failure: BiometricError?

  @ScaledMetric private var iconSize: CGFloat = 56
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    ZStack {
      Color.Brand.forest600
        .ignoresSafeArea()

      ViewThatFits(in: .vertical) {
        content
        ScrollView { content }
      }
      .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
    }
    .task { await authenticate() }
  }

  @ViewBuilder
  private var content: some View {
    VStack(spacing: 32) {
      Image("AppLogo")
        .resizable()
        .scaledToFit()
        .frame(width: 160)
        .accessibilityHidden(true)

      VStack(spacing: 16) {
        Image(systemName: biometry.systemImage)
          .font(.system(size: iconSize))
          .foregroundStyle(.white)
          .accessibilityHidden(true)

        Text("Sign in with \(biometry.displayName)")
          .font(.brand(.title3, weight: .semibold))
          .foregroundStyle(.white)

        if let message = failure?.message(for: biometry) {
          Text(message)
            .font(.brand(.callout))
            .foregroundStyle(.white)
            // Without this the stacks can squeeze the message and cut off its last line.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 40)
        }
      }
      .multilineTextAlignment(.center)

      VStack(spacing: 12) {
        Button {
          Task { await authenticate() }
        } label: {
          Text(failure == nil ? "Use \(biometry.displayName)" : "Try again")
            .font(.brand(.callout, weight: .semibold))
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .foregroundStyle(.white)
            .background(Color.white.opacity(0.25))
            .clipShape(.rect(cornerRadius: 8))
        }

        Button {
          Task { await signOut() }
        } label: {
          Text("Use password instead")
            .font(.brand(.footnote))
            .foregroundStyle(Color.Brand.forest100)
            .frame(minHeight: 44)
        }
        .accessibilityLabel(String(localized: "Sign in with password"))
        .accessibilityHint("Returns to the login form")
      }
      .padding(.horizontal, 40)
      .disabled(isSigningOut)
      .opacity(isSigningOut ? 0 : 1)
      .overlay {
        if isSigningOut {
          ProgressView()
            .tint(.white)
            .accessibilityLabel(String(localized: "Signing out"))
        }
      }
    }
  }

  /// Only "Use password instead" signs out. A lockout or a denied permission stays here with the reason.
  private func authenticate() async {
    do {
      try await authManager.authenticateWithBiometrics()
    } catch {
      // Another iPad window may have unlocked the app while this one's prompt was failing.
      guard authManager.isLocked else { return }
      failure = error as? BiometricError ?? .failed
      if failure == .cancelled { failure = nil }
      guard let message = failure?.message(for: biometry) else { return }
      AccessibilityNotification.Announcement(message).post()
    }
  }

  /// The lock stays up until the account is gone; sign-out waits on the network first.
  private func signOut() async {
    guard !isSigningOut else { return }
    isSigningOut = true
    // logout() logs a failed server sign-out and still clears local state, and never throws in practice;
    // `try?` only discards the throwing signature, so there is nothing to show the user.
    try? await authManager.logout()
  }
}
