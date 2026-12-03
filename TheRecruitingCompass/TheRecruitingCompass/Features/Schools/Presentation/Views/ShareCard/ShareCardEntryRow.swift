import SwiftUI

/// School-detail entry point; only built for an offer or a commitment (see `ShareCardKind`).
struct ShareCardEntryRow: View {
  let kind: ShareCardKind
  let onShare: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Text(kind.entryPointCopy)
        .font(.brand(.subheadline))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(action: onShare) {
        Label("Share", systemImage: "square.and.arrow.up")
          .font(.brand(.subheadline, weight: .semibold))
          .frame(minWidth: 44, minHeight: 44)
      }
      .buttonStyle(.bordered)
      .accessibilityLabel(kind.sheetTitle)
      .accessibilityIdentifier("share-card-entry")
    }
    .padding(.horizontal)
    .padding(.bottom, 8)
    .background(Color(.systemBackground))
  }
}
