import SwiftUI

struct ConferenceBadge: View {
  let conference: String

  var body: some View {
    Text(conference)
      .font(.brand(.caption))
      .fontWeight(.medium)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(Color.Surface.muted)
      .foregroundStyle(.secondary)
      .clipShape(Capsule())
      .accessibilityLabel(String(localized: "Conference: \(conference)"))
  }
}
