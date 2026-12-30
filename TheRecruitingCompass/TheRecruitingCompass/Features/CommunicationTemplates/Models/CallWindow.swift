import Foundation

/// One of the two times an athlete offers for a call, as it reads in the message.
///
/// Ported from web `domain/outreach/callTimes.ts`. Both run the cases in
/// `message-goal-cases.json`, so change the rules on both or neither.
struct CallWindow: Equatable, Sendable {
  /// yyyy-MM-dd
  var date = ""
  /// HH:mm, 24-hour
  var start = ""
  var end = ""

  private static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  private static func clock(_ time: String) -> (text: String, half: String) {
    let hour = Int(time.prefix(2)) ?? 0
    let shown = hour % 12 == 0 ? 12 : hour % 12
    return ("\(shown):\(time.dropFirst(3).prefix(2))", hour < 12 ? "AM" : "PM")
  }

  /// "Tue, Jan 12, 4:00–5:30 PM". Nil until it's a real stretch of time.
  var text: String? {
    guard !date.isEmpty, !start.isEmpty, end > start, let day = TemplateComputed.parseDate(date) else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let parts = calendar.dateComponents([.weekday, .month, .day], from: day)
    guard let weekday = parts.weekday, let month = parts.month, let dayOfMonth = parts.day else { return nil }
    let from = Self.clock(start)
    let to = Self.clock(end)
    let times = from.half == to.half
      ? "\(from.text)–\(to.text) \(to.half)"
      : "\(from.text) \(from.half)–\(to.text) \(to.half)"
    return "\(Self.weekdays[weekday - 1]), \(Self.months[month - 1]) \(dayOfMonth), \(times)"
  }

  /// Blank until a time and its zone are both known: a time without one can't be kept.
  static func text(for windows: [CallWindow], timeZone: String) -> String {
    let times = windows.compactMap(\.text)
    return times.isEmpty || timeZone.isEmpty ? "" : "\(times.joined(separator: " or ")) \(timeZone)"
  }
}

/// Named without standard or daylight, so they stay right all year.
enum CallTimeZone: String, CaseIterable, Sendable {
  case eastern = "ET"
  case central = "CT"
  case mountain = "MT"
  case arizona = "Arizona time"
  case pacific = "PT"
  case alaska = "Alaska time"
  case hawaii = "Hawaii time"

  var label: String {
    switch self {
    case .eastern: return String(localized: "Eastern (ET)")
    case .central: return String(localized: "Central (CT)")
    case .mountain: return String(localized: "Mountain (MT)")
    case .arizona: return String(localized: "Arizona")
    case .pacific: return String(localized: "Pacific (PT)")
    case .alaska: return String(localized: "Alaska")
    case .hawaii: return String(localized: "Hawaii")
    }
  }

  /// Nil when it isn't one we name, so the athlete picks instead of us guessing.
  init?(identifier: String) {
    switch identifier {
    case "America/New_York", "America/Detroit", "America/Indiana/Indianapolis", "America/Kentucky/Louisville":
      self = .eastern
    case "America/Chicago": self = .central
    case "America/Denver", "America/Boise": self = .mountain
    case "America/Phoenix": self = .arizona
    case "America/Los_Angeles": self = .pacific
    case "America/Anchorage": self = .alaska
    case "Pacific/Honolulu": self = .hawaii
    default: return nil
    }
  }
}
