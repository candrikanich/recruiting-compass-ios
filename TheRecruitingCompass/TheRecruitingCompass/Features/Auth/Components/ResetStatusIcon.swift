import SwiftUI

/// Decorative status mark for the password-reset steps. Unlike `VerificationStatusIcon`, it makes no claim about
/// the account's email verification, so VoiceOver reads nothing for it; the text beside it carries the meaning.
struct ResetStatusIcon: View {
  enum Outcome {
    case success
    case failure
  }

  let outcome: Outcome
  @ScaledMetric(relativeTo: .largeTitle) private var backgroundSize: CGFloat = 80
  @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 40

  private var symbolName: String {
    outcome == .success ? "checkmark.circle.fill" : "xmark.circle.fill"
  }

  private var tint: Color {
    outcome == .success ? Color.successGreen : Color.errorRed
  }

  var body: some View {
    ZStack {
      Circle()
        .fill(tint.opacity(0.15))
        .frame(width: backgroundSize, height: backgroundSize)
      Image(systemName: symbolName)
        .font(.system(size: iconSize))
        .foregroundStyle(tint)
    }
    .accessibilityHidden(true)
  }
}
