import Foundation

/// A date or range of days as written on a page.
struct PageDate: Equatable {
  let start: Date
  let end: Date
  /// False when the page left the year out and it had to be worked out.
  let hasYear: Bool
  /// The page wrote a range that ends before it starts.
  var isContradictory = false

  func overlaps(_ other: PageDate) -> Bool { start <= other.end && other.start <= end }
  func contains(_ other: PageDate) -> Bool { start <= other.start && other.end <= end }
}

/// Finds the dates in a line of text. Without a year, a date is taken as its next occurrence after `today`.
struct PageDateReader {
  let calendar: Calendar
  let today: Date

  func dates(in line: String) -> [PageDate] {
    namedMonthDates(in: line) + numericDates(in: line) + weekdayDates(in: line)
  }

  private static let leadIn = regex(#"^(?:[\s,&/•–—-]|and\b|to\b|(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*+\.?)*$"#)

  /// A time, a place or a count may follow the date. Any other word may say it's something else.
  private static let otherWord = regex(
    #"^[^a-z0-9]*(?!(?:at|from|start(?:s|ing)?|time|noon|location|where|venue|check|early|register|by|spots?"#
      + #"|(?:mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?|sun)(?:day)?)\b)[a-z]"#)

  /// Nothing but its weekday comes before the date, and nothing after it says it's something else, such as "Prices go up
  /// January 10, 2027" or "January 10, 2027: Applications open".
  func isOnlyAboutDate(_ line: String) -> Bool {
    let ranges = [Self.named, Self.numeric].compactMap { $0.firstRange(in: line) }
    guard let first = ranges.min(by: { $0.lowerBound < $1.lowerBound }) else { return false }
    return Self.leadIn.matches(String(line[..<first.lowerBound])) && !Self.otherWord.matches(String(line[first.upperBound...]))
  }

  // MARK: Dates in a form this doesn't read

  /// "may" is left out because it's also an ordinary word.
  private static let monthExceptMay = #"(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|june?|july?|aug(?:ust)?"#
    + #"|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"#

  private static let readDate = "◊"
  private static let unread = regex([
    #"\b\d{4}-\d{1,2}-\d{1,2}\b|(?<![\d.-])\d{1,2}([.-])\d{1,2}\1(?:\d{4}|\d{2})(?![\d-])"#,
    #"\b(?:mon|tues|wednes|thurs|fri|satur|sun)day,? (?:the )?\d{1,2}(?:st|nd|rd|th)\b"#,
    // "24/7" and "1/2 day" aren't dates.
    #"(?<![\d/$.,])(?:0?[1-9]|1[0-2])/(?:0?[1-9]|[12]\d|3[01])(?![\d/]|[\s-]*(?:days?|off|price)\b)"#,
    #"\b\d{1,2}(?:st|nd|rd|th)?[\s-]+(?:of\s+)?"# + monthExceptMay + #"\b"#,
    // "Jun-14", "June14", "June the 14th"
    #"\b(?:"# + monthExceptMay + #"|may)(?:-|\s+the\s+)?\d{1,2}(?!\d)"#,
    // "5 may attend" isn't a date, "5 May 2027" is.
    #"\b\d{1,2}(?:(?:st|nd|rd|th)\s+(?:of\s+)?may\b|\s+may,?\s+\d{4})"#,
    // "June 7-10, 2027 & 14-17"
    readDate + #"\s*(?:,|&|\+|/|\band\b|\bor\b)\s*\d{1,2}(?:st|nd|rd|th)?(?!\d|:|\s*(?:[ap]\.?m\b|noon)|[a-z])"#
  ].joined(separator: "|"))

  /// It may be a second date for the event, so it counts against the ones that can be read.
  func hasUnreadDate(_ line: String) -> Bool {
    let rest = [Self.named, Self.numeric, Self.weekday].reduce(line) { $1.replacingMatches(in: $0, with: " \(Self.readDate) ") }
    return Self.unread.matches(rest)
  }

  // MARK: January 16-17, 2027

  private static let month = "(?<![a-z])(" + monthExceptMay + #"|may)\.?\s+"#
  /// Not the start of a longer number, a clock time, an hour or an age group ("14U").
  private static let day = #"(\d{1,2})(?!\d|:\d|\s*(?:[ap]\.?m\b|noon))(?:st|nd|rd|th)?(?![a-z])"#
  private static let year = #"(?:,?\s+(\d{4})(?!\d))?"#
  private static let separator = #"\s*(-|–|—|to|through|thru|&|and)\s*"#

  private static let endWeekday = #"(?:(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*\.?,?\s+)?"#

  /// 1 month, 2 day, 3 more days ("17th, 24th"), 4 year, 5 separator, 6 end month, 7 end day, 8 end year.
  private static let named = regex(
    month + day + #"((?:,\s*(?:and\s+|&\s*)?\d{1,2}(?:st|nd|rd|th)\b)*)"# + year
      + "(?:" + separator + endWeekday + "(?:" + month + ")?" + day + year + ")?")

  private func namedMonthDates(in line: String) -> [PageDate] {
    Self.named.matches(in: line, range: NSRange(line.startIndex..., in: line)).flatMap { match -> [PageDate] in
      func group(_ index: Int) -> String? { Range(match.range(at: index), in: line).map { String(line[$0]) } }
      guard let startMonth = group(1).flatMap(Self.monthNumber), let startDay = group(2).flatMap({ Int($0) }) else { return [] }
      let firstYear = group(4).flatMap { Int($0) }
      let lastYear = group(8).flatMap { Int($0) }
      let extraDays = Self.numbers(in: group(3) ?? "")

      // After a full date, "- 14" is an age group, a time or a count, unless it names a month.
      guard let endDay = group(7).flatMap({ Int($0) }), firstYear == nil || group(6) != nil else {
        return ([startDay] + extraDays).compactMap { single(month: startMonth, day: $0, year: firstYear) }
      }
      let endMonth = group(6).flatMap(Self.monthNumber) ?? startMonth
      let isList = ["&", "and"].contains(group(5)?.lowercased()) && !(endMonth == startMonth && endDay == startDay + 1)
      if isList || !extraDays.isEmpty {
        let startYear = firstYear ?? lastYear.map { endMonth < startMonth ? $0 - 1 : $0 }
        return ([startDay] + extraDays).compactMap { single(month: startMonth, day: $0, year: startYear) }
          + [single(month: endMonth, day: endDay, year: lastYear ?? firstYear)].compactMap { $0 }
      }
      let first = Written(month: startMonth, day: startDay, year: firstYear)
      return [range(from: first, to: Written(month: endMonth, day: endDay, year: lastYear))].compactMap { $0 }
    }
  }

  private func single(month: Int, day: Int, year: Int?) -> PageDate? {
    guard let date = date(year: year ?? nextYear(month: month, day: day), month: month, day: day) else { return nil }
    return PageDate(start: date, end: date, hasYear: year != nil)
  }

  private struct Written {
    let month: Int
    let day: Int
    let year: Int?
  }

  private func range(from first: Written, to last: Written) -> PageDate? {
    let crossesNewYear = last.month < first.month
    let startYear = first.year ?? last.year.map { crossesNewYear ? $0 - 1 : $0 } ?? nextYear(month: first.month, day: first.day)
    let endYear = last.year ?? (crossesNewYear ? startYear + 1 : startYear)
    guard let start = date(year: startYear, month: first.month, day: first.day),
          let end = date(year: endYear, month: last.month, day: last.day) else { return nil }
    let hasYear = first.year != nil || last.year != nil
    guard start <= end else { return PageDate(start: start, end: start, hasYear: hasYear, isContradictory: true) }
    return PageDate(start: start, end: end, hasYear: hasYear)
  }

  // MARK: 01/16/27 - 01/17/27

  private static let numericDay = #"(?<![\d/])(\d{1,2})/(\d{1,2})/(\d{4}|\d{2})(?![\d/])"#
  private static let numeric = regex(numericDay + #"(?:\s*(?:-|–|—|to|through)\s*"# + endWeekday + numericDay + ")?")

  private func numericDates(in line: String) -> [PageDate] {
    Self.numeric.matches(in: line, range: NSRange(line.startIndex..., in: line)).compactMap { match in
      func number(_ index: Int) -> Int? { Range(match.range(at: index), in: line).flatMap { Int(line[$0]) } }
      func written(from index: Int) -> Written? {
        guard let month = number(index), let day = number(index + 1), let year = number(index + 2) else { return nil }
        return Written(month: month, day: day, year: year < 100 ? 2000 + year : year)
      }
      guard let first = written(from: 1) else { return nil }
      return range(from: first, to: written(from: 4) ?? first)
    }
  }

  // MARK: Saturday, 1/16

  /// Without a weekday, "1/16" could be a fraction or a score.
  private static let weekday = regex(
    #"\b(?:mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?|sun)(?:day)?\.?,?\s+(\d{1,2})/(\d{1,2})(?![\d/])"#)

  private func weekdayDates(in line: String) -> [PageDate] {
    Self.weekday.groups(in: line).compactMap { groups in
      guard let month = Int(groups[0]), let day = Int(groups[1]) else { return nil }
      return single(month: month, day: day, year: nil)
    }
  }

  // MARK: Helpers

  /// Nil for a day that doesn't exist, such as February 31.
  private func date(year: Int, month: Int, day: Int) -> Date? {
    let parts = DateComponents(year: year, month: month, day: day)
    guard let date = calendar.date(from: parts),
          calendar.dateComponents([.year, .month, .day], from: date) == parts else { return nil }
    return date
  }

  private func nextYear(month: Int, day: Int) -> Int {
    let year = calendar.component(.year, from: today)
    guard let date = date(year: year, month: month, day: day) else { return year }
    return date < today ? year + 1 : year
  }

  private static func monthNumber(_ name: String) -> Int? {
    let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    return months.firstIndex(of: String(name.lowercased().prefix(3))).map { $0 + 1 }
  }

  private static func numbers(in text: String) -> [Int] {
    text.split { !$0.isNumber }.compactMap { Int($0) }
  }
}

/// The patterns are constants, so a bad one is a programming error the tests catch.
func regex(_ pattern: String, options: NSRegularExpression.Options = .caseInsensitive) -> NSRegularExpression {
  do {
    return try NSRegularExpression(pattern: pattern, options: options)
  } catch {
    preconditionFailure("Invalid pattern: \(pattern)")
  }
}

extension NSRegularExpression {
  func matches(_ text: String) -> Bool {
    firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
  }

  func firstRange(in text: String) -> Range<String.Index>? {
    firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).flatMap { Range($0.range, in: text) }
  }

  /// The capture groups of every match, with "" for a group that didn't take part.
  func groups(in text: String) -> [[String]] {
    matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
      (1..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
    }
  }

  func removingMatches(from text: String) -> String { replacingMatches(in: text, with: "") }

  func replacingMatches(in text: String, with template: String) -> String {
    stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
  }
}
