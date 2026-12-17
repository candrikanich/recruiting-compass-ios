import SwiftUI

struct EmptyDashboardState: View {
  let onAddSchool: () -> Void

  var body: some View {
    EmptyStateView(
      icon: "location.fill",
      title: String(localized: "Start your recruiting journey"),
      message: String(localized: "Add your first school to begin tracking your recruiting journey"),
      actionTitle: String(localized: "Add your first school"),
      actionHint: String(localized: "Opens the form to add a school"),
      action: onAddSchool
    )
  }
}

#Preview {
  EmptyDashboardState(onAddSchool: {})
}
