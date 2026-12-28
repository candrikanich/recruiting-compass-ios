import Foundation

enum DateFormatting {
  static func mediumDateShortTime(_ date: Date) -> String {
    date.formatted(date: .abbreviated, time: .shortened)
  }

  static func shortDate(_ date: Date) -> String {
    date.formatted(date: .numeric, time: .omitted)
  }

  static func mediumDate(_ date: Date) -> String {
    date.formatted(date: .abbreviated, time: .omitted)
  }

  /// Shared formatter for ISO date export ("yyyy-MM-dd") — keep as DateFormatter for POSIX locale control
  static let isoExportFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f
  }()

  // MARK: - Date-only values
  // Postgres `date` columns hold a calendar day, not an instant. Date pickers and `formatted()` use
  // the phone's time zone, so reading or writing these in UTC moves them a day in the US.

  private static var dateOnlyStyle: Date.ISO8601FormatStyle {
    Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
  }

  /// Local midnight on the day named by "yyyy-MM-dd".
  static func parseDateOnly(_ string: String) -> Date? {
    try? dateOnlyStyle.parse(string)
  }

  /// "yyyy-MM-dd" for the local day containing `date`.
  static func dateOnlyString(from date: Date) -> String {
    dateOnlyStyle.format(date)
  }

  /// Converts an ISO date string ("yyyy-MM-dd") to a display string ("Apr 15, 2026")
  static func isoDateString(_ isoDate: String) -> String {
    let components = isoDate.split(separator: "-").compactMap { Int($0) }
    guard components.count == 3 else { return isoDate }
    let date = DateComponents(
      calendar: .current,
      year: components[0], month: components[1], day: components[2]
    ).date
    return date?.formatted(.dateTime.month(.abbreviated).day().year()) ?? isoDate
  }

  /// Converts an ISO date range to "Apr 15, 2026" or "Apr 15 – Jun 5, 2026"
  static func isoDateRangeString(from startDate: String, to endDate: String?) -> String {
    let start = isoDateString(startDate)
    guard let endDate, endDate != startDate else { return start }
    let endComponents = endDate.split(separator: "-").compactMap { Int($0) }
    guard endComponents.count == 3,
          let end = DateComponents(
            calendar: .current,
            year: endComponents[0], month: endComponents[1], day: endComponents[2]
          ).date else { return "\(start) – \(isoDateString(endDate))" }
    return "\(start) – \(end.formatted(.dateTime.month(.abbreviated).day().year()))"
  }
}
