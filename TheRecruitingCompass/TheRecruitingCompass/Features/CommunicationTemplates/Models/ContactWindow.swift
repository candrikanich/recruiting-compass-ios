import Foundation

enum ContactWindowState: String, Sendable { case pre, open }

/// Whether the coach may reply yet, as far as we can stand behind it.
enum ContactStatus: String, Sendable { case before, open, unknown }

/// One `contact_window_rules` row (global reference config).
struct ContactWindowRule: Codable, Sendable, Equatable {
  let sport: String       // lowercase sport, or "*" for the division default
  let division: String    // D1 | D2 | D3 | NAIA | JUCO
  let ruleKind: String    // date_before_grade | date_after_grade | date_in_spring_of_grade | unrestricted
  let reference: String?  // grade the window anchors to, e.g. "junior"
  let windowDate: String? // display date, e.g. "Aug 1" or "Wednesday after Labor Day"
  let notes: String?
  /// "male" | "female"; nil applies to everyone in the sport.
  var gender: String?
  var sourceUrl: String?
  /// When someone last read the rule at `sourceUrl`, yyyy-MM-dd.
  var lastVerifiedOn: String?

  fileprivate var isVerified: Bool { sourceUrl?.isEmpty == false && lastVerifiedOn?.isEmpty == false }

  enum CodingKeys: String, CodingKey {
    case sport, division, notes, reference, gender
    case sourceUrl = "source_url"
    case lastVerifiedOn = "last_verified_on"
    case ruleKind = "rule_kind"
    case windowDate = "window_date"
  }
}

struct ContactWindowInput {
  var sport: String?
  var division: String?
  var gender: String?
  var gradYear: Int?
  var today: Date = Date()
}

struct ContactWindowResult: Equatable {
  /// Decides which library templates show. Open when we can't tell, which includes a
  /// rule nobody has checked: its date can't pick the intro.
  let state: ContactWindowState
  /// Unknown unless a rule that was checked against its source decided it.
  var status: ContactStatus = .unknown
  let opensOn: Date?
  let rule: ContactWindowRule?
}

/// Per-sport / per-division NCAA contact-window logic (1:1 port of web `utils/contactWindow.ts`).
/// Fails OPEN everywhere — a config gap must never gate outreach.
enum ContactWindow {
  private static let gradeByReference: [String: Int] =
    ["freshman": 9, "sophomore": 10, "junior": 11, "senior": 12]
  private static let months: [String: Int] = [
    "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
    "jul": 7, "aug": 8, "sep": 9, "sept": 9, "oct": 10, "nov": 11, "dec": 12]

  /// Parse "Aug 1" / "Sept 15" → (month 1-12, day). Nil if unparseable.
  private static func parseWindowDate(_ raw: String?) -> (month: Int, day: Int)? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespaces).lowercased()
      .replacingOccurrences(of: ".", with: "")
    let parts = trimmed.split(separator: " ", maxSplits: 1).map(String.init)
    guard parts.count == 2, let month = months[parts[0]], let day = Int(parts[1]), day > 0
    else { return nil }
    return (month, day)
  }

  private static let daysAfterLaborDay = ["tuesday": 1, "wednesday": 2, "thursday": 3, "friday": 4]

  /// "Wednesday after Labor Day" → that September day in one year. Labor Day is
  /// September's first Monday.
  private static func parseLaborDayDate(_ raw: String?, year: Int) -> (month: Int, day: Int)? {
    let words = (raw ?? "").lowercased().split(separator: " ").map(String.init)
    let calendar = Calendar(identifier: .gregorian)
    guard words.count == 4, Array(words.dropFirst()) == ["after", "labor", "day"],
          let daysAfter = daysAfterLaborDay[words[0]],
          let firstOfMonth = calendar.date(from: DateComponents(year: year, month: 9, day: 1))
    else { return nil }
    let sundayBasedWeekday = calendar.component(.weekday, from: firstOfMonth) - 1
    let laborDay = 1 + (8 - sundayBasedWeekday) % 7
    return (9, laborDay + daysAfter)
  }

  static func computeWindowOpenDate(_ rule: ContactWindowRule, gradYear: Int) -> Date? {
    if rule.ruleKind == "unrestricted" { return nil }
    guard let grade = gradeByReference[(rule.reference ?? "").lowercased()] else { return nil }
    let endYear = gradYear - (12 - grade)                       // spring the grade completes
    let year = rule.ruleKind == "date_before_grade" ? endYear - 1 : endYear
    guard let parsed = parseWindowDate(rule.windowDate) ?? parseLaborDayDate(rule.windowDate, year: year)
    else { return nil }
    return Calendar(identifier: .gregorian).date(
      from: DateComponents(year: year, month: parsed.month, day: parsed.day))
  }

  /// Most specific rule: exact (sport, division) → ("*", division) → nil. A rule for the
  /// athlete's own gender beats one for everyone.
  private static func selectRule(_ rules: [ContactWindowRule], input: ContactWindowInput,
                                 division: String) -> ContactWindowRule? {
    let sportKey = (input.sport ?? "").trimmingCharacters(in: .whitespaces).lowercased()
    let matching = rules.filter { $0.division == division && ($0.gender == nil || $0.gender == input.gender) }
    let forDivision = matching.filter { $0.gender != nil } + matching.filter { $0.gender == nil }
    return forDivision.first { $0.sport.lowercased() == sportKey && !sportKey.isEmpty }
      ?? forDivision.first { $0.sport == "*" }
  }

  static func evaluate(rules: [ContactWindowRule], input: ContactWindowInput) -> ContactWindowResult {
    guard let division = input.division, let gradYear = input.gradYear else {
      return ContactWindowResult(state: .open, opensOn: nil, rule: nil)
    }
    guard let rule = selectRule(rules, input: input, division: division) else {
      return ContactWindowResult(state: .open, opensOn: nil, rule: nil)
    }
    guard rule.isVerified else { return ContactWindowResult(state: .open, opensOn: nil, rule: rule) }
    guard let opensOn = computeWindowOpenDate(rule, gradYear: gradYear) else {
      let isOpen = rule.ruleKind == "unrestricted"
      return ContactWindowResult(state: .open, status: isOpen ? .open : .unknown, opensOn: nil, rule: rule)
    }
    let isBefore = input.today < opensOn
    return ContactWindowResult(
      state: isBefore ? .pre : .open, status: isBefore ? .before : .open,
      opensOn: opensOn, rule: rule)
  }
}
