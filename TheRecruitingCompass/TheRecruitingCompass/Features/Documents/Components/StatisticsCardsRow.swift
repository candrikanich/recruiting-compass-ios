import SwiftUI

struct DocumentStatisticsCardsRow: View {
  let statistics: DocumentStatistics

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 12) {
        DocumentStatCard(
          label: "Total Documents",
          value: "\(statistics.total)",
          color: Color.accentPrimary
        )
        DocumentStatCard(
          label: "Shared Documents",
          value: "\(statistics.shared)",
          color: Color.successGreen
        )
        DocumentStatCard(
          label: "Most Common Type",
          value: statistics.mostCommonType,
          color: Color.Category.gold
        )
        DocumentStatCard(
          label: "Total Storage",
          value: statistics.totalStorageMB > 0
            ? "\(statistics.totalStorageMB.formatted(.number.precision(.fractionLength(1)))) MB"
            : "Phase 5",
          color: .orange
        )
      }
      .padding(.horizontal)
    }
    .scrollIndicators(.hidden)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(String(localized: "Document statistics: \(statistics.total) total, \(statistics.shared) shared"))
  }
}

private struct DocumentStatCard: View {
  let label: LocalizedStringKey
  let value: String
  let color: Color

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.brand(.caption))
        .foregroundStyle(.secondary)
      Text(value)
        .font(.brand(.title2))
        .bold()
        .monospacedDigit()
        .foregroundStyle(color)
    }
    .frame(minWidth: 140, minHeight: 80)
    .padding(12)
    .background(Color.Surface.card)
    .clipShape(.rect(cornerRadius: 12))
    .brandShadowSm()
  }
}
