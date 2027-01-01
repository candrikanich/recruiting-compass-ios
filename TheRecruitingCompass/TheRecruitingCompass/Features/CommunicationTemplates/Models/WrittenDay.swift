import Foundation

/// Days as they're written in a message. Writing an event date and checking it before sending share
/// these, so they can't drift apart. Mirrors web `closestUtcDay` (utils/localDate.ts).
enum WrittenDay {
  private static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
  }()

  /// `month` is 1 to 12. A day the month doesn't have rolls over, so Feb 29 is Mar 1 in a common year.
  static func date(year: Int, month: Int, day: Int) -> Date? {
    calendar.date(from: DateComponents(year: year, month: month, day: day))
  }

  /// `iso` is yyyy-MM-dd, or longer.
  static func date(_ iso: String) -> Date? {
    let parts = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    return date(year: parts[0], month: parts[1], day: parts[2])
  }

  /// Which day a month and day written without a year means: the closest one, the earlier on a tie.
  static func closest(month: Int, day: Int, today: String) -> Date? {
    guard let now = date(today) else { return nil }
    let thisYear = calendar.component(.year, from: now)
    return [thisYear - 1, thisYear, thisYear + 1]
      .compactMap { date(year: $0, month: month, day: day) }
      .min { abs($0.timeIntervalSince(now)) < abs($1.timeIntervalSince(now)) }
  }

  /// ", 2027" for a day in another calendar year than `today`, or one that month and day alone
  /// would read back as another year's ("Jul 18" in January means last July). Otherwise empty.
  static func yearSuffix(_ iso: String, today: String) -> String {
    guard let written = date(iso) else { return "" }
    let parts = calendar.dateComponents([.year, .month, .day], from: written)
    guard let year = parts.year, let month = parts.month, let day = parts.day else { return "" }
    let readsBack = closest(month: month, day: day, today: today) == written
    return year == Int(today.prefix(4)) && readsBack ? "" : ", \(year)"
  }
}
