import SwiftUI

/// Loading placeholder for a pushed detail screen: an identity card and a few section cards, shaped like the page
/// that replaces it. It is drawn while the zoom push runs, so it stays to a handful of plain shapes (no map, no
/// images) and keeps the main thread free for the transition. VoiceOver hears one "Loading <thing>" element.
struct DetailSkeleton: View {
  /// Spoken once, e.g. "Loading coach details".
  let label: String
  var sectionCount: Int = 3

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      card {
        HStack(alignment: .top, spacing: 12) {
          Circle()
            .fill(SkeletonListView.avatarFill)
            .frame(width: 48, height: 48)
          VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Placeholder full name")
              .font(.brand(.headline))
            Text(verbatim: "Placeholder role")
              .font(.brand(.caption))
            Text(verbatim: "Placeholder organization")
              .font(.brand(.caption))
          }
        }
        Text(verbatim: "placeholder@example.edu")
          .font(.brand(.caption))
      }
      ForEach(0..<sectionCount, id: \.self) { _ in
        card {
          Text(verbatim: "Placeholder section")
            .font(.brand(.footnote, weight: .semibold))
          Text(verbatim: "Placeholder detail text that wraps")
            .font(.brand(.body))
          Text(verbatim: "Placeholder detail")
            .font(.brand(.body))
        }
      }
      Spacer(minLength: 0)
    }
    .redacted(reason: .placeholder)
    .padding()
    .shimmer()
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityAddTraits(.updatesFrequently)
  }

  private func card(@ViewBuilder _ content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 12, content: content)
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(uiColor: .secondarySystemBackground))
      .clipShape(.rect(cornerRadius: 12))
  }
}

#Preview {
  DetailSkeleton(label: "Loading coach details")
}
