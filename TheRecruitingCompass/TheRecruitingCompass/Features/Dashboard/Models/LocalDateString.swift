import Foundation

/// The device-local calendar day as `yyyy-MM-dd`, for filtering Postgres `date` columns (e.g. `events.start_date`).
/// A `date` column has no time zone, so "today" must be the user's local day, not the UTC one; web's
/// `getLocalToday()` makes the same choice.
enum LocalDateString {
  static func today(now: Date = .now, calendar: Calendar = .current) -> String {
    let gregorian = Calendar(identifier: .gregorian)
    // Re-read the local year/month/day through the Gregorian calendar so a Buddhist/Japanese device calendar
    // never writes a non-Gregorian year.
    var local = gregorian
    local.timeZone = calendar.timeZone
    let day = local.dateComponents([.year, .month, .day], from: now)
    return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
  }
}
