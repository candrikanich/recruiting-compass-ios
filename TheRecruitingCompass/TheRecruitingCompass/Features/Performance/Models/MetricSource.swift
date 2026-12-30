import Foundation

/// Where a metric came from ("Team stats", "Coach", an event's name). Shown next to the date in coach
/// messages, so it stays one short line of the athlete's own words. Mirrors web `utils/metrics/source.ts`.
enum MetricSource {
  static let maxLength = 80

  /// Suggestions only: any text is allowed. Keep them true for every sport.
  static let suggestions = [
    String(localized: "Self-reported"),
    String(localized: "Coach"),
    String(localized: "Team stats"),
    String(localized: "Official results")
  ]

  static func normalized(_ source: String?) -> String? {
    let oneLine = (source ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    let text = oneLine.prefix(maxLength).trimmingCharacters(in: .whitespaces)
    return text.isEmpty ? nil : text
  }
}
