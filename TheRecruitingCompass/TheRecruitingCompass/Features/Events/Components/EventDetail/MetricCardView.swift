import SwiftUI

struct MetricCardView: View {
  private enum Layout {
    static let contentSpacing: CGFloat = 8
    static let valueSpacing: CGFloat = 4
    static let cornerRadius: CGFloat = 12
  }

  let metric: PerformanceMetric

  var body: some View {
    VStack(alignment: .leading, spacing: Layout.contentSpacing) {
      HStack {
        Text(metric.displayName)
          .font(.brand(.subheadline))
          .fontWeight(.medium)
        Spacer()
        if metric.verified {
          Image(systemName: "checkmark.seal.fill")
            .foregroundStyle(Color.successGreen)
            .accessibilityLabel(String(localized: "Verified"))
        }
      }

      HStack(alignment: .firstTextBaseline, spacing: Layout.valueSpacing) {
        Text(metric.formattedValue)
          .font(.brand(.title2))
          .bold()
          .monospacedDigit()
          .foregroundStyle(.primary)
      }

      Text(verbatim: sourceAndDate)
        .font(.brand(.caption))
        .foregroundStyle(.secondary)

      if let notes = metric.notes, !notes.isEmpty {
        Text(notes)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }
    }
    .padding()
    .background(Color(.secondarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: Layout.cornerRadius))
    .accessibilityElement(children: .combine)
    .accessibilityLabel(metricAccessibilityLabel)
  }

  private var sourceAndDate: String {
    MetricSource.normalized(metric.source) == nil
      ? String(localized: "No source added, \(metric.formattedDate)") : metric.sourceAndDate
  }

  private var metricAccessibilityLabel: String {
    let verifiedStatus = metric.verified ? String(localized: "Verified") : String(localized: "Not verified")
    return String(localized: "\(metric.displayName), \(metric.formattedValue), \(sourceAndDate), \(verifiedStatus)")
  }
}
