import Foundation

/// Reads and writes the DATE columns in the device's time zone, so the day shown is the day that was picked.
enum LetterDate {
  private static let formatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    return formatter
  }()

  static func date(from day: String) -> Date? { formatter.date(from: day) }

  static func day(from date: Date) -> String { formatter.string(from: date) }

  static func display(_ day: String) -> String {
    date(from: day)?.formatted(date: .abbreviated, time: .omitted) ?? day
  }
}
