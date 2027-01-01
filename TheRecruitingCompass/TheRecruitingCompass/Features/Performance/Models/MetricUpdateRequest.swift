import Foundation

struct MetricUpdateRequest: Codable, Sendable {
  let metricType: String?
  let value: Double?
  let unit: String?
  let recordedDate: String?
  let verified: Bool?
  /// `nil` leaves the saved notes alone; `.some(nil)` clears them.
  let notes: String??
  let isPrimary: Bool?
  /// `nil` leaves the saved source alone; `.some(nil)` clears it.
  let source: String??

  init(
    metricType: String? = nil,
    value: Double? = nil,
    unit: String? = nil,
    recordedDate: String? = nil,
    verified: Bool? = nil,
    notes: String?? = nil,
    isPrimary: Bool? = nil,
    source: String?? = nil
  ) {
    self.metricType = metricType
    self.value = value
    self.unit = unit
    self.recordedDate = recordedDate
    self.verified = verified
    self.notes = notes
    self.isPrimary = isPrimary
    self.source = source
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encodeIfPresent(metricType, forKey: .metricType)
    try container.encodeIfPresent(value, forKey: .value)
    try container.encodeIfPresent(unit, forKey: .unit)
    try container.encodeIfPresent(recordedDate, forKey: .recordedDate)
    try container.encodeIfPresent(verified, forKey: .verified)
    if let notes {
      try container.encode(notes, forKey: .notes)
    }
    try container.encodeIfPresent(isPrimary, forKey: .isPrimary)
    if let source {
      try container.encode(source, forKey: .source)
    }
  }

  enum CodingKeys: String, CodingKey {
    case metricType = "metric_type"
    case value
    case unit
    case recordedDate = "recorded_date"
    case verified
    case notes
    case isPrimary = "is_primary"
    case source
  }
}
