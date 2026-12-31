import Foundation

struct NewMetricData {
  /// Neutral default = the first metric of the registry's default order. The
  /// sport-aware default is applied by `EventMetricForm` once the athlete's
  /// sport is known (this model is constructed before sport is available).
  static let defaultMetricType = MetricType(
    rawValue: MetricRegistry.types(forSport: nil).first ?? MetricType.velocity.rawValue
  )

  var metricType: MetricType = NewMetricData.defaultMetricType
  var valueText: String = ""
  var unit: String = ""
  var notes: String = ""
  var source: String = ""

  /// Every known metric has one unit. Only "other" is the athlete's to choose.
  var savedUnit: String { metricType.unitIsFixed ? metricType.defaultUnit : unit }

  var isTime: Bool { MetricEntry.isTime(metricType, unit: savedUnit) }

  var hasValue: Bool { !valueText.trimmingCharacters(in: .whitespaces).isEmpty }
}
