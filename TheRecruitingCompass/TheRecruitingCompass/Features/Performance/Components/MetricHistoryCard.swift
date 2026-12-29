import SwiftUI

struct MetricHistoryCard: View {
  let metric: PerformanceMetric
  let onEdit: () -> Void
  let onDelete: () -> Void
  let onTogglePrimary: () -> Void

  private var primaryButtonLabel: String {
    metric.isPrimary
      ? String(localized: "Clear headline metric")
      : String(localized: "Set as headline metric")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 6) {
            Text(metric.displayName)
              .font(.brand(.headline))
            if metric.isPrimary {
              Text("Headline")
                .font(.brand(.caption2))
                .fontWeight(.semibold)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.accentPrimary.opacity(0.12))
                .foregroundStyle(Color.accentPrimary)
                .clipShape(Capsule())
            }
          }
          Text(metric.formattedDate)
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
        }

        Spacer()

        HStack(spacing: 8) {
          rowButton(
            tint: metric.isPrimary ? Color.accentPrimary : Color.secondary,
            fill: Color.accentPrimary.opacity(metric.isPrimary ? 0.18 : 0.1),
            action: onTogglePrimary
          ) {
            Image(systemName: metric.isPrimary ? "star.fill" : "star")
          }
          .accessibilityLabel(primaryButtonLabel)

          rowButton(tint: .accentPrimary, fill: Color.accentPrimary.opacity(0.1), action: onEdit) { Text("Edit") }

          rowButton(tint: .errorRed, fill: Color.errorRed.opacity(0.1), action: onDelete) { Text("Delete") }
        }
      }

      HStack(spacing: 24) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Value")
            .font(.brand(.caption))
            .foregroundStyle(.secondary)
          Text(metric.formattedValue)
            .font(.brand(.subheadline))
            .bold()
        }

        if metric.verified {
          VStack(alignment: .leading, spacing: 2) {
            Text("Status")
              .font(.brand(.caption))
              .foregroundStyle(.secondary)
            Label("Verified", systemImage: "checkmark.seal.fill")
              .font(.brand(.caption))
              .fontWeight(.semibold)
              .foregroundStyle(Color.successGreen)
          }
        }
      }

      if let notes = metric.notes, !notes.isEmpty {
        Divider()
        Text(notes)
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
          .lineLimit(3)
      }
    }
    .padding()
    .background(Color.Surface.card)
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .brandShadowSm()
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      metric.isPrimary
        ? String(localized: "\(metric.displayName), \(metric.formattedValue), headline metric, recorded \(metric.formattedDate)")
        : String(localized: "\(metric.displayName), \(metric.formattedValue), recorded \(metric.formattedDate)")
    )
  }

  private func rowButton<Label: View>(
    tint: Color, fill: Color, action: @escaping () -> Void, @ViewBuilder label: () -> Label
  ) -> some View {
    Button(action: action) {
      label()
        .font(.brand(.caption))
        .fontWeight(.semibold)
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(minWidth: 44, minHeight: 44)
        .background(fill)
        .foregroundStyle(tint)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
  }
}
