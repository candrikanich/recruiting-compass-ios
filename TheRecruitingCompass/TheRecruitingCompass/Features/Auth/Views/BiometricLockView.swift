import SwiftUI

struct BiometricLockView: View {
  let authManager: AuthManager
  @State private var isSigningOut = false

  @ScaledMetric private var iconSize: CGFloat = 56
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    ZStack {
      Color.Brand.forest600
        .ignoresSafeArea()

      VStack(spacing: 32) {
        Image("AppLogo")
          .resizable()
          .scaledToFit()
          .frame(width: 160)
          .accessibilityHidden(true)

        VStack(spacing: 16) {
          Image(systemName: "faceid")
            .font(.system(size: iconSize))
            .foregroundStyle(.white)
            .accessibilityHidden(true)

          Text("Sign in with Face ID")
            .font(.brand(.title3, weight: .semibold))
            .foregroundStyle(.white)
        }

        VStack(spacing: 12) {
          Button(action: { Task { await authenticate() } }) {
            Text("Use Face ID")
              .font(.brand(.callout, weight: .semibold))
              .frame(maxWidth: .infinity)
              .frame(minHeight: 48)
              .foregroundStyle(.white)
              .background(Color.white.opacity(0.25))
              .clipShape(.rect(cornerRadius: 8))
          }
          .accessibilityLabel(String(localized: "Sign in with Face ID"))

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
      .frame(maxWidth: sizeClass == .regular ? 672 : .infinity)
    }
    .task { await authenticate() }
  }

  private func authenticate() async {
    do {
      try await authManager.authenticateWithBiometrics()
    } catch BiometricError.cancelled {
      // User cancelled — stay on lock screen so they can retry
    } catch {
      // Another iPad window may have unlocked the app while this one's prompt was failing.
      guard authManager.isLocked else { return }
      await signOut()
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
