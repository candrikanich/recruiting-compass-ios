import SwiftUI

struct MetricsSectionView: View {
  private enum Layout {
    static let rowInsets = EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)
  }

  /// The newest few, out of `total` logged at this event.
  let metrics: [PerformanceMetric]
  let total: Int
  let showMetricForm: Bool
  @Binding var newMetricData: NewMetricData
  /// The athlete's `primary_sport`, which decides the metrics on offer.
  let sport: String?
  let isSavingMetric: Bool
  let problem: String?
  let onDeleteMetric: (String) async -> Void
  let onSaveMetric: () async -> Void
  let onStartAdd: () -> Void
  let onCancelAdd: () -> Void
  var onExport: (() -> Void)?

  var body: some View {
    Section {
      ForEach(metrics) { metric in
        MetricCardView(metric: metric)
          .listRowInsets(Layout.rowInsets)
          .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
              Task { await onDeleteMetric(metric.id) }
            } label: {
              Label("Delete \(metric.displayName) metric", systemImage: "trash")
            }
          }
      }

      if total > metrics.count {
        Text("These are the newest \(metrics.count) of \(total).")
          .font(.brand(.subheadline))
          .foregroundStyle(.secondary)
        NavigationLink("See them all in Performance") { PerformanceDashboardView() }.frame(minHeight: 44)
      }

      if showMetricForm {
        EventMetricForm(
          data: $newMetricData,
          sport: sport,
          isSaving: isSavingMetric,
          problem: problem,
          onSave: { Task { await onSaveMetric() } },
          onCancel: onCancelAdd
        )
        .listRowInsets(Layout.rowInsets)
      }

      if !showMetricForm {
        Button {
          onStartAdd()
        } label: {
          Label("Add metric", systemImage: "plus.circle")
        }
        .accessibilityLabel(String(localized: "Add a new performance metric"))
      }
    } header: {
      HStack {
        Text("Metrics recorded at this event")
        Spacer()
        if !metrics.isEmpty, let onExport {
          Button {
            onExport()
          } label: {
            Image(systemName: "square.and.arrow.up")
          }
          .buttonStyle(.plain)
          .accessibilityLabel(String(localized: "Export metrics"))
          .accessibilityHint("Exports metrics as CSV file")
        }
        Text("\(total)")
          .font(.brand(.caption))
          .foregroundStyle(.secondary)
      }
    }
  }
}
