import Foundation

/// The relative date on an inbox row, matching web `ProfileInbox.vue` `formatLeadDate`: "Today" inside the first 24
/// hours, "Nd ago" through 6 days, then "Mon D".
enum LeadDateFormatter {
  static func text(for createdAt: String, now: Date = Date()) -> String? {
    guard let date = parse(createdAt) else { return nil }
    let days = Int(now.timeIntervalSince(date) / 86_400)
    if days < 1 { return String(localized: "Today") }
    if days < 7 { return String(localized: "\(days)d ago") }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.setLocalizedDateFormatFromTemplate("MMMd")
    return formatter.string(from: date)
  }

  /// Postgres sends microseconds and a `+00:00` offset, which the fractional ISO formatter handles only sometimes.
  private static func parse(_ raw: String) -> Date? {
    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = withFraction.date(from: raw) { return date }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    if let date = plain.date(from: raw) { return date }
    let trimmed = raw.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
    return plain.date(from: trimmed)
  }
}
