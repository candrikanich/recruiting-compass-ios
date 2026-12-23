import SwiftUI

struct DashboardLogoutButton: View {
  let isLoggingOut: Bool
  let onLogout: () async -> Void

  var body: some View {
    Button(
      action: { Task { await onLogout() } },
      label: {
        HStack {
          Image(systemName: "rectangle.portrait.and.arrow.right")
            .accessibilityHidden(true)
          Text(isLoggingOut ? String(localized: "Logging out...") : String(localized: "Log out"))
            .font(.brand(.callout, weight: .semibold))
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 48)
        .foregroundStyle(.white)
        .background(Color.Brand.red600)
        .clipShape(.rect(cornerRadius: 8))
      }
    )
    .disabled(isLoggingOut)
    .opacity(isLoggingOut ? 0.6 : 1)
    .padding(.horizontal)
    .accessibilityLabel(isLoggingOut ? String(localized: "Logging out") : String(localized: "Log out"))
    .accessibilityHint("Ends your session and returns to the login screen")
  }
}
