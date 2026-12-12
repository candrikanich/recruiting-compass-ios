import SwiftUI

/// Decorative check for the password-reset steps. Unlike `VerificationStatusIcon`, it makes no claim about
/// the account's email verification, so VoiceOver reads nothing for it.
struct ResetSuccessIcon: View {
  @ScaledMetric(relativeTo: .largeTitle) private var backgroundSize: CGFloat = 80
  @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 40

  var body: some View {
    ZStack {
      Circle()
        .fill(Color.successGreen.opacity(0.15))
        .frame(width: backgroundSize, height: backgroundSize)
      Image(systemName: "checkmark.circle.fill")
        .font(.system(size: iconSize))
        .foregroundStyle(Color.successGreen)
    }
    .accessibilityHidden(true)
  }
}
