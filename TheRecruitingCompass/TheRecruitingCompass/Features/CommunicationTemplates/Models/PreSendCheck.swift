import Foundation

/// Something to look at before a message goes to a coach. A block holds the send; a warning can
/// be dismissed.
struct PreSendIssue: Equatable, Hashable, Identifiable, Sendable {
  enum Severity: String, Sendable { case block, warn }
  /// The kind of problem.
  let kind: String
  let severity: Severity
  let message: String
  /// A new problem of the same kind shows again after the last one was dismissed.
  var id: String { "\(kind):\(message)" }
}

/// Ported from web `domain/outreach/preSendCheck.ts`. Both run the cases in
/// `message-goal-cases.json`, so change the rules on both or neither.
struct PreSendCheck {
  struct Note: Equatable { let text, starter: String }
  struct Film: Equatable { let url: String; let isBroken: Bool }

  let subject: String
  let body: String
  /// yyyy-MM-dd, in the athlete's time zone.
  let today: String
  let coachLastName: String
  let schoolName: String
  /// The family's other schools. Nil when they couldn't be loaded.
  let otherSchools: [String]?
  /// Names that belong in the message even if a school shares them: people, the high school, the
  /// hometown, the event.
  let knownNames: [String]
  /// The reason for writing to this school. Nil when the message has no place for one.
  let note: Note?
  /// The film the message links. Nil when it has no place for one.
  let film: Film?
  /// False for a message about something that already happened.
  let looksAhead: Bool
  /// The athlete's own notes, which can mention a past date on purpose.
  let notes: [String]

  /// Things only the athlete can check.
  static let selfChecks = [
    String(localized: "I read this out loud"),
    String(localized: "A parent or someone I trust reviewed it")
  ]

  private var text: String { "\(subject)\n\(body)" }

  var issues: [PreSendIssue] {
    ([placeholderIssue] + schoolIssues + [coachIssue, noteIssue, filmIssue, pastDateIssue]).compactMap { $0 }
  }

  private static func matches(_ pattern: String, in text: String) -> [[String?]] {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
      (0..<match.numberOfRanges).map { index in
        Range(match.range(at: index), in: text).map { String(text[$0]) }
      }
    }
  }

  private static func listed(_ names: [String]) -> String { names.joined(separator: ", ") }

  private static func unique(_ names: [String]) -> [String] {
    names.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
  }

  private static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

  // MARK: - Placeholders

  private var placeholderIssue: PreSendIssue? {
    // An event can be saved as "Fall Showcase [14U-18U]". That isn't a blank to fill.
    let written = knownNames.filter { $0.contains("[") }
      .reduce(text) { $0.replacingOccurrences(of: Self.trimmed($1), with: " ") }
    guard let found = Self.matches(#"\{\{[^}\n]*\}\}|\[[^\[\]\n]{1,60}\]"#, in: written).first?[0] else { return nil }
    return .init(
      kind: "placeholder", severity: .block,
      message: String(localized: "Replace \(found) with your own words, or take it out."))
  }

  // MARK: - Schools

  /// "Lakeshore" for "Lakeshore University" or "University of Lakeshore".
  static func shortSchoolName(_ name: String) -> String {
    trimmed(name
      .replacingOccurrences(of: #"^(?:The )?(?:University|College) of "#, with: "", options: .regularExpression)
      .replacingOccurrences(of: #" (?:University|College)$"#, with: "", options: .regularExpression))
  }

  /// Capitalized words beside a school's name that don't make it a longer one:
  /// "The Purdue", "Purdue Baseball", "Purdue in February".
  private static let notBefore =
    "The|A|I|At|In|To|For|From|And|But|Or|With|If|When|While|Why|How|Since|As|Is|My|Your|Hi|Hello|Dear|Go"
  private static let notAfter = """
    I|Baseball|Softball|Soccer|Football|Basketball|Volleyball|Lacrosse|Hockey|Ice|Field|Track|Cross|Swimming|\
    Tennis|Golf|Wrestling|Rowing|Gymnastics|Water|Beach|Men|Women|Athletics|Coach|Camp|Prospect|\
    Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec|\
    January|February|March|April|June|July|August|September|October|November|December|\
    Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|Spring|Summer|Fall|Winter
    """
  private static let longerBefore =
    "(?<![\\p{L}\\p{N}])(?!(?:\(notBefore)) $)\\p{Lu}[\\p{L}'’&]* $"
  /// Read from the name's last word: "Ohio State University Buckeye" is still Ohio State.
  private static let longerAfter =
    "^\\p{L}*(?:[–-]| (?:at|in) |(?<!University|College) )(?!(?:\(notAfter))(?!\\p{L}))\\p{Lu}"

  private static func wholeName(_ names: [String]) -> String {
    let alternatives = names.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
    return "(?<![\\p{L}\\p{N}])(?:\(alternatives))(?![\\p{L}\\p{N}])"
  }

  /// Other schools named in the text. One pass, longest first, so "Ohio State" is never read as
  /// "Ohio". Capitals must match: "rice" isn't Rice. A full name that may be part of a longer one,
  /// like "Purdue Fort Wayne", only counts as unsure.
  private var schoolsNamed: (sure: [String], unsure: [String]) {
    let own = ([schoolName, Self.shortSchoolName(schoolName)] + knownNames).map(Self.trimmed)
    let others = (otherSchools ?? []).map(Self.trimmed).filter { !$0.isEmpty && !own.contains($0) }
    let shorts = others.map(Self.shortSchoolName)
      .filter { !$0.isEmpty && !own.contains($0) && !others.contains($0) }
    let names = Self.unique(own + others + shorts).filter { !$0.isEmpty }.sorted { $0.count > $1.count }
    guard !names.isEmpty, let regex = try? NSRegularExpression(pattern: Self.wholeName(names)) else { return ([], []) }

    let withoutLinks = text.replacingOccurrences(of: #"\S*(?://|@)\S*"#, with: " ", options: .regularExpression)
    var sure: [String] = [], unsure: [String] = []
    for match in regex.matches(in: withoutLinks, range: NSRange(withoutLinks.startIndex..., in: withoutLinks)) {
      guard let range = Range(match.range, in: withoutLinks) else { continue }
      let name = String(withoutLinks[range])
      guard !own.contains(name) else { continue }
      let lastWord = name.split(separator: " ").last.map(String.init) ?? name
      let isPartOfLonger = !Self.matches(Self.wholeName([name]), in: schoolName).isEmpty
        || !Self.matches(Self.longerBefore, in: String(withoutLinks[..<range.lowerBound])).isEmpty
        || !Self.matches(Self.longerAfter, in: lastWord + withoutLinks[range.upperBound...]).isEmpty
      if others.contains(name), !isPartOfLonger { sure.append(name) } else { unsure.append(name) }
    }
    return (Self.unique(sure), Self.unique(unsure))
  }

  private var schoolIssues: [PreSendIssue?] {
    let named = schoolsNamed
    var issues: [PreSendIssue?] = []
    if !named.sure.isEmpty {
      let school = schoolName.isEmpty ? String(localized: "a different school") : schoolName
      issues.append(.init(
        kind: "wrongSchool", severity: .block,
        message: String(localized: "This message names \(Self.listed(named.sure)), but it's going to \(school).")))
    } else if !named.unsure.isEmpty {
      let school = schoolName.isEmpty ? String(localized: "this school") : schoolName
      issues.append(.init(
        kind: "maybeWrongSchool", severity: .warn,
        message: String(localized: """
          This message mentions \(Self.listed(named.unsure)). Check that it's meant for \(school).
          """)))
    }
    if otherSchools == nil {
      issues.append(.init(
        kind: "schoolsUnchecked", severity: .warn,
        message: String(localized: "We couldn't check for other schools' names. Make sure the school is right.")))
    }
    return issues
  }

  // MARK: - Coach and reason

  private var coachIssue: PreSendIssue? {
    let coach = Self.trimmed(coachLastName)
    guard coach.isEmpty || !text.contains(coach) else { return nil }
    let name = coach.replacingOccurrences(
      of: "^Coach ", with: "", options: [.regularExpression, .caseInsensitive])
    return .init(
      kind: "coachName", severity: .warn,
      message: coach.isEmpty
        ? String(localized: "This coach has no last name saved, so the greeting may be missing one.")
        : String(localized: "Coach \(name) isn't named in this message."))
  }

  private var noteIssue: PreSendIssue? {
    guard let note else { return nil }
    if Self.trimmed(note.text).isEmpty {
      return .init(
        kind: "noteMissing", severity: .warn,
        message: String(localized: "Say why you're writing to this program."))
    }
    guard body.contains(note.starter) else { return nil }
    return .init(
      kind: "noteStarter", severity: .warn,
      message: String(localized: "Your reason is still the starter sentence. Make it about this program."))
  }

  // MARK: - Video

  private static func isWebLink(_ link: String) -> Bool {
    !matches(#"^https?://[^\s/?#]+\.[^\s/?#.]{2,}([/?#]\S*)?$"#, in: link).isEmpty
  }

  private var filmIssue: PreSendIssue? {
    let line = Self.matches(#"(?m)^(?:Film|Video):[ \t]*(\S.*)$"#, in: body).first?[1].map(Self.trimmed)
    let linked = film.map { !$0.url.isEmpty && body.contains($0.url) } ?? false
    if line.map({ !Self.isWebLink($0) }) == true || (linked && film.map { !Self.isWebLink($0.url) } == true) {
      return .init(
        kind: "filmMalformed", severity: .warn,
        message: String(localized: "Your video link doesn't look complete. It should start with https://."))
    }
    if film != nil, line == nil, !linked {
      return .init(
        kind: "filmMissing", severity: .warn,
        message: String(localized: "There's no video link in this message."))
    }
    guard linked, film?.isBroken == true else { return nil }
    return .init(
      kind: "filmBroken", severity: .warn,
      message: String(localized: "Your video link may not work. Open it before you send."))
  }

  // MARK: - Dates

  private static let month = """
    Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|June?|July?|Aug(?:ust)?|\
    Sept?(?:ember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?
    """
  private static let writtenDate =
    "\\b(\(month))\\.? (\\d{1,2})(?!\\d)(?:st|nd|rd|th)?"
    + "(?: ?[–-] ?(?:(\(month))\\.? )?(\\d{1,2})(?![\\d:]))?(?:,? (20\\d{2}))?"
  private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

  /// A date with no year means the closest one: in December, "Jan 12" is next month.
  private func isPast(month: String, day: Int, year: String?) -> Bool {
    let number = (Self.months.firstIndex(of: String(month.prefix(3))) ?? 0) + 1
    func distance(_ year: Int) -> Int? {
      MessageGoal.daysBetween(today, String(format: "%04d-%02d-%02d", year, number, day))
    }
    if let year = year.flatMap(Int.init) { return (distance(year) ?? 0) < 0 }
    let thisYear = Int(today.prefix(4)) ?? 0
    let closest = [thisYear - 1, thisYear, thisYear + 1].compactMap(distance).min { abs($0) < abs($1) }
    return (closest ?? 0) < 0
  }

  /// Dates that are over. A range is over when its last day is.
  private func pastDates(in text: String) -> [String] {
    Self.matches(Self.writtenDate, in: text).compactMap { match in
      guard let written = match[0], let month = match[1], let day = match[2].flatMap(Int.init) else { return nil }
      let endDay = match[4].flatMap(Int.init)
      let last = endDay.flatMap { match[3] != nil || $0 >= day ? (match[3] ?? month, $0) : nil } ?? (month, day)
      return isPast(month: last.0, day: last.1, year: match[5]) ? written : nil
    }
  }

  private var pastDateIssue: PreSendIssue? {
    guard looksAhead else { return nil }
    let upcoming = notes.map(Self.trimmed).filter { !$0.isEmpty }
      .reduce(text) { $0.replacingOccurrences(of: $1, with: " ") }
    let past = Self.unique(pastDates(in: upcoming))
    guard !past.isEmpty else { return nil }
    return .init(
      kind: "pastDate", severity: .warn, message: String(localized: "\(Self.listed(past)) has already passed."))
  }
}
