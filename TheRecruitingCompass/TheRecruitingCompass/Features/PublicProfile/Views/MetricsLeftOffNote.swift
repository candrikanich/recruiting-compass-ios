import SwiftUI

/// Tells the athlete which metrics the public profile leaves off, and how to get them back on.
struct MetricsLeftOffNote: View {
  let labels: [String]
  let addSource: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("""
        Left off the public profile until a source is added: \(labels.joined(separator: ", ")). \
        "Self-reported" is fine.
        """)
        .font(.brand(.footnote))
        .foregroundStyle(Color.Text.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("publicMetricsLeftOff")
      Button(action: addSource) {
        Text("Add a source")
          .font(.brand(.footnote, weight: .semibold))
          .frame(minHeight: 44)
          .contentShape(Rectangle())
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.Surface.muted)
    .clipShape(RoundedRectangle(cornerRadius: 12))
  }
}
