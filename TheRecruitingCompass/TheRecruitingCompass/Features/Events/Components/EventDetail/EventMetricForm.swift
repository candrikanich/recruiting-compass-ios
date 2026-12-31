import SwiftUI

struct EventMetricForm: View {
  private enum Layout {
    static let contentSpacing: CGFloat = 12
    static let cornerRadius: CGFloat = 12
  }

  @Binding var data: NewMetricData
  /// The athlete's `primary_sport`, which decides the metrics on offer. Without one, only "Other" is.
  let sport: String?
  let isSaving: Bool
  /// Why the typed result can't be saved.
  var problem: String?
  let onSave: () -> Void
  let onCancel: () -> Void

  private var types: [MetricType] {
    let sportTypes = MetricRegistry.types(forSport: sport).map(MetricType.init(rawValue:))
    return sportTypes.isEmpty ? [.other] : sportTypes
  }

  var body: some View {
    VStack(spacing: Layout.contentSpacing) {
      Picker("Metric type", selection: $data.metricType) {
        ForEach(types) { type in
          Text(type.displayName).tag(type)
        }
      }
      .accessibilityLabel(String(localized: "Metric type"))
      .accessibilityHint("Select the type of metric to record")

      HStack(spacing: Layout.contentSpacing) {
        TextField("Value", text: $data.valueText)
          .keyboardType(data.isTime ? .numbersAndPunctuation : .decimalPad)
          .textFieldStyle(.roundedBorder)
          .accessibilityLabel(String(localized: "Metric value"))
          .accessibilityHint(data.isTime ? "Enter a time, such as 1:52.4 or 52.41" : "Enter a number")

        if data.metricType.unitIsFixed {
          if !data.savedUnit.isEmpty {
            Text(verbatim: data.savedUnit)
              .foregroundStyle(.secondary)
              .accessibilityLabel("Unit of measurement, \(data.savedUnit)")
          }
        } else {
          Picker("Unit", selection: $data.unit) {
            ForEach(MetricType.unitVocabulary, id: \.self) { unit in
              Text(unit.isEmpty ? String(localized: "No unit") : unit).tag(unit)
            }
          }
          .labelsHidden()
          .accessibilityLabel("Unit of measurement")
        }
      }

      if let problem {
        Text(verbatim: problem)
          .font(.brand(.subheadline))
          .foregroundStyle(Color.errorRed)
          .frame(maxWidth: .infinity, alignment: .leading)
      }

      MetricSourceField(source: $data.source)

      TextField("Notes (optional)", text: $data.notes, axis: .vertical)
        .lineLimit(2...4)
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel(String(localized: "Metric notes"))

      HStack(spacing: Layout.contentSpacing) {
        Button("Cancel", action: onCancel)
          .buttonStyle(.bordered)
          .frame(minHeight: 44)
          .accessibilityLabel(String(localized: "Cancel adding metric"))

        Button(action: onSave) {
          if isSaving {
            ProgressView()
          } else {
            Text("Save metric")
          }
        }
        .buttonStyle(.borderedProminent)
        .frame(minHeight: 44)
        .disabled(!data.hasValue || isSaving)
        .accessibilityLabel(isSaving ? String(localized: "Saving metric") : String(localized: "Save metric"))
      }
    }
    .padding()
    .background(Color(.secondarySystemBackground))
    .clipShape(RoundedRectangle(cornerRadius: Layout.cornerRadius))
    .onAppear(perform: applySportDefault)
    .onChange(of: sport) { applySportDefault() }
    .onChange(of: problem) { _, problem in
      if let problem { AccessibilityNotification.Announcement(problem).post() }
    }
  }

  /// Snap the selection to the sport's first metric when the current default
  /// isn't part of this sport's list (e.g. baseball's `velocity` under a
  /// basketball athlete), so the picker never opens on an out-of-sport metric.
  private func applySportDefault() {
    guard !types.contains(data.metricType) else { return }
    data.metricType = types[0]
  }
}
