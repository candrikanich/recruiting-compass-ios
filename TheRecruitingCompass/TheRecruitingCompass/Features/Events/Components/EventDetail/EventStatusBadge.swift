import SwiftUI

struct EventStatusBadge: View {
  let registered: Bool
  let attended: Bool

  var body: some View {
    BadgeLabel(text: label, color: color)
  }

  private var label: String {
    if attended { return String(localized: "Attended") }
    if registered { return String(localized: "Registered") }
    return String(localized: "Not registered")
  }

  private var color: Color {
    if attended { return Color.successGreen }
    if registered { return Color.accentPrimary }
    return Color.Category.slate
  }
}
