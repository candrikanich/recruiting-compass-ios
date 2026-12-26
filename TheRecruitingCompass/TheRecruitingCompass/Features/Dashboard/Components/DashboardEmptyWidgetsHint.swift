import SwiftUI

/// The one line that replaces every empty widget: shown only while at least one widget is hidden for having
/// nothing in it. Plain secondary text on purpose, so it never competes with the real calls to action.
struct DashboardEmptyWidgetsHint: View {
  static let text = String(localized: "More widgets appear as you add coaches, events and interactions.")

  var body: some View {
    Text(Self.text)
      .font(.brand(.footnote))
      .foregroundStyle(Color.secondaryText)
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityIdentifier("dashboard-empty-widgets-hint")
  }
}
