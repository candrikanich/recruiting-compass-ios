import SwiftUI

struct SizeBadge: View {
  let size: SchoolSize

  var body: some View {
    Text(size.displayName)
      .font(.brand(.caption))
      .fontWeight(.semibold)
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .background(Color.Surface.muted)
      .foregroundStyle(.secondary)
      .clipShape(Capsule())
      .accessibilityLabel(String(localized: "Size: \(size.displayName)"))
  }
}
