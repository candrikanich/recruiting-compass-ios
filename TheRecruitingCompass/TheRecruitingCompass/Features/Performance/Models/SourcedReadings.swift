import Foundation

/// Which readings may be shown to a coach, shared by the resume and the public profile: only ones that say
/// where they came from, one per kind. Mirrors web `utils/metrics/sourced.ts`.
struct SourcedReadings: Sendable {
  static let maxShown = 4

  struct Reading: Sendable {
    let type: String
    let def: MetricDef
    /// Formatted, without the unit.
    let value: String
    let source: String
    /// "Oct 4, 2026"
    let date: String
    /// The stored values the order is decided by.
    let recordedDate: String
    let createdAt: String
    let isVerified: Bool

    var sourceAndDate: String { "\(source), \(date)" }
  }

  /// The newest sourced reading of each kind: primary kinds first, then newest. Not cut to the limit.
  let chosen: [Reading]
  let primaryTypes: Set<String>
  /// Labels of the kinds left off because no reading of theirs has a source.
  let unsourced: [String]

  init(_ rows: [TemplateMetricRow]) {
    let usable = rows.compactMap(Usable.init)

    var newest: [String: Reading] = [:]
    for item in usable {
      let (type, row) = (item.type, item.row)
      guard let source = MetricSource.normalized(row.source), let recorded = row.recordedDate,
            let date = TemplateComputed.fullDate(recorded) else { continue }
      let reading = Reading(
        type: type, def: item.def, value: item.value, source: source, date: date,
        recordedDate: recorded, createdAt: row.createdAt ?? "", isVerified: row.verified ?? false)
      if let known = newest[type], !Self.isNewer(reading, than: known) { continue }
      newest[type] = reading
    }

    let primary = Set(usable.filter { $0.row.isPrimary ?? false }.map(\.type))
    primaryTypes = primary
    chosen = newest.values.sorted { lhs, rhs in
      let isLeft = primary.contains(lhs.type), isRight = primary.contains(rhs.type)
      return isLeft != isRight ? isLeft : Self.isNewer(lhs, than: rhs)
    }

    var labels: [String] = []
    for item in usable where newest[item.type] == nil {
      if !labels.contains(item.def.label) { labels.append(item.def.label) }
    }
    unsourced = labels
  }

  /// By the day it was recorded, then when it was typed in. The kind only makes a full tie repeatable.
  static func isNewer(_ lhs: Reading, than rhs: Reading) -> Bool {
    if lhs.recordedDate != rhs.recordedDate { return lhs.recordedDate > rhs.recordedDate }
    if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
    return lhs.type < rhs.type
  }

  /// A reading with something to show. The saved unit and display text can be stale, so the format comes
  /// from the registry.
  private struct Usable {
    let type: String
    let def: MetricDef
    let value: String
    let row: TemplateMetricRow

    init?(_ row: TemplateMetricRow) {
      guard let type = row.metricType else { return nil }
      let def = MetricRegistry.def(for: type)
      let value = row.value.map(def.format.apply)
        ?? (row.displayValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      guard !value.isEmpty else { return nil }
      (self.type, self.def, self.value, self.row) = (type, def, value, row)
    }
  }
}
