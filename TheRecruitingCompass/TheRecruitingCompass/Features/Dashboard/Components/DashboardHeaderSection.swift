import SwiftUI

struct DashboardHeaderSection: View {
  let isEmpty: Bool
  let userFirstName: String

  var body: some View {
    Text(isEmpty
      ? String(localized: "Welcome, \(userFirstName)!")
      : String(localized: "Welcome back, \(userFirstName)!"))
      .font(.brand(.title2))
      .bold()
      .accessibilityAddTraits(.isHeader)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct DashboardErrorSection: View {
  let message: String
  let onDismiss: () -> Void

  var body: some View {
    ErrorBanner(message: message, onDismiss: onDismiss)
      .accessibilityAddTraits(.updatesFrequently)
  }
}
