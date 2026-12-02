import SwiftUI

/// Full-screen loading placeholder for list screens: a few redacted rows that keep the list's shape
/// while data is in flight. VoiceOver hears one "Loading <thing>" element; the placeholder rows are not exposed at all.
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
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    // One element for the whole skeleton; `.ignore` removes the placeholder rows from the accessibility tree,
    // which UI tests can observe (they still see `.accessibilityHidden` views, so that would be unverifiable).
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityAddTraits(.updatesFrequently)
  }
}

extension SkeletonListView {
  /// Avatar placeholder fill. Adaptive and darker than the page in both themes: `Surface.muted` and `slate100`
  /// sit within ~1.03:1 of the light page background once the shimmer dims them.
  static let avatarFill = Color.Surface.borderStrong
}

private struct SkeletonListRow: View {
  var body: some View {
    HStack(spacing: 12) {
      Circle()
        .fill(SkeletonListView.avatarFill)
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
