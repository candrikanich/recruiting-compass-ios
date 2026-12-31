import Foundation

/// A result as the athlete wrote it, and the number it stands for. Mirrors web `utils/metrics/entry.ts`.
struct MetricEntry: Equatable, Sendable {
  let value: Double
  let text: String

  /// Reads "92.1", "92.1 mph" or, for a time, "1:52.4" (saved as 112.4 seconds). Nil when it isn't a number.
  init?(_ typed: String, type: MetricType, unit: String) {
    let isTime = Self.isTime(type, unit: unit)
    let suffix = unit.isEmpty && isTime ? "sec" : unit
    var entry = typed.trimmingCharacters(in: .whitespacesAndNewlines)
    if !suffix.isEmpty, entry.lowercased().hasSuffix(suffix.lowercased()) {
      entry = entry.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)
    }
    if entry.wholeMatch(of: /-?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)/) != nil, let number = Double(entry) {
      value = number
    } else if isTime, let seconds = Self.seconds(fromClock: entry) {
      value = seconds
    } else {
      return nil
    }
    text = entry
  }

  /// "92.1 mph", "35%", "1:52.4". Minutes and seconds need no unit.
  func displayText(unit: String) -> String {
    if unit.isEmpty || text.contains(":") { return text }
    return unit == "%" ? "\(text)%" : "\(text) \(unit)"
  }

  /// Some times are kept as minutes and seconds, others as plain seconds.
  static func isTime(_ type: MetricType, unit: String) -> Bool {
    unit.trimmingCharacters(in: .whitespaces).lowercased() == "sec"
      || MetricRegistry.knownDef(for: type.rawValue)?.format == .duration
  }

  /// "1:52.4", or "1:02:03" with hours.
  private static func seconds(fromClock text: String) -> Double? {
    guard let match = text.wholeMatch(of: /(?:([0-9]+):(?=[0-5][0-9]:))?([0-9]+):([0-5][0-9](?:\.[0-9]+)?)/),
          let minutes = Double(match.2), let seconds = Double(match.3)
    else { return nil }
    let hours = match.1.flatMap { Double($0) } ?? 0
    // Adding decimals can leave 112.41000000000001.
    return ((hours * 3600 + minutes * 60 + seconds) * 1000).rounded() / 1000
  }
}
