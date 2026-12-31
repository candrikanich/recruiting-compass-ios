import SwiftUI

struct EventStatusBadge: View {
  let status: EventStatus

  var body: some View {
    BadgeLabel(text: status.label, color: color)
  }

  private var color: Color {
    switch status {
    case .attended: return Color.successGreen
    case .registered: return Color.accentPrimary
    case .considering, .notRegistered: return Color.Category.slate
    }
  }
}
