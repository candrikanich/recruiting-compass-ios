import Foundation

/// The one rule for an event that runs past midnight, shared by what the forms show and what they save.
/// Days are "yyyy-MM-dd" and times "HH:mm", as stored: wall-clock values, worked out in GMT so a daylight-saving
/// change on the phone can't skip or repeat a day.
enum EventEnd {
  /// The day the event ends on when its end time is earlier in the day than its start: the next one. Nil when the
  /// end date needs no change, including an end date already set to another day.
  nonisolated static func rolledDay(start: String, end: String?, startTime: String?, endTime: String?) -> String? {
    // An empty start time needs no check of its own: no end time sorts before it.
    guard let startTime, let endTime, !endTime.isEmpty, endTime < startTime,
          (end ?? start) == start, let day = try? dayStyle.parse(start)
    else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.date(byAdding: .day, value: 1, to: day).map(dayStyle.format)
  }

  static func note(_ day: String) -> String {
    var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day().year()
    style.timeZone = .gmt
    let date = (try? dayStyle.parse(day)).map { $0.formatted(style) } ?? day
    return String(localized: "Ends the next day, \(date)")
  }

  static func announcement(_ day: String?) -> String {
    day.map(note) ?? String(localized: "No longer ends the next day")
  }

  private nonisolated static var dayStyle: Date.ISO8601FormatStyle {
    Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
  }
}
