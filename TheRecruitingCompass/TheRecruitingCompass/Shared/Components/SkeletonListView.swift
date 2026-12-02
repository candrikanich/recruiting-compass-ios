import SwiftUI

/// Full-screen loading placeholder for list screens: a few redacted rows that keep the list's shape
/// while data is in flight. VoiceOver hears one "Loading <thing>" element; the placeholder rows are hidden.
struct SkeletonListView: View {
  /// Spoken once, e.g. "Loading coaches".
  let label: String
  var rowCount: Int = 6

  var body: some View {
    VStack(spacing: 0) {
      ForEach(0..<rowCount, id: \.self) { _ in
        SkeletonListRow()
      }
      Spacer(minLength: 0)
    }
    .shimmer()
    .accessibilityHidden(true)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .overlay {
      Color.clear
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.updatesFrequently)
    }
  }
}

private struct SkeletonListRow: View {
  var body: some View {
    HStack(spacing: 12) {
      Circle()
        .fill(Color.Brand.slate100)
        .frame(width: 40, height: 40)
      VStack(alignment: .leading, spacing: 6) {
        Text(verbatim: "Placeholder name")
          .font(.brand(.body))
        Text(verbatim: "Placeholder detail text")
          .font(.brand(.caption))
      }
      Spacer()
    }
    .redacted(reason: .placeholder)
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
  }
}

#Preview {
  SkeletonListView(label: "Loading coaches")
}
