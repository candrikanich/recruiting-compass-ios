import Foundation

/// "Who recruits my area?": which coach a school's athlete has saved as the answer, and what that
/// means for the next message.
///
/// Ported from web `domain/outreach/areaCoach.ts` and `openingLine.ts`. Both platforms run the cases in
/// `message-goal-cases.json`, so change the rules on both or neither.
enum AreaCoachSource: String, CaseIterable, Sendable {
  case coachReply = "coach_reply"
  case staffPage = "staff_page"
  case other
}

/// What a school row holds about its area coach. The three columns are written and cleared together.
struct SavedAreaCoach: Equatable, Sendable {
  let coachId: String
  var source: AreaCoachSource?
  /// yyyy-MM-dd
  var confirmedOn: String?
}

enum AreaCoachState: String, Sendable {
  /// Nobody at the school has been contacted and no area coach is saved.
  case ask
  /// This coach told the athlete, "that's me".
  case answered

  /// Nil for neither, so the usual rules apply.
  /// - Parameter isSchoolContacted: Nil when it couldn't be checked, so nothing is claimed about it.
  static func of(
    areaCoachId: String?, source: String?, coachId: String, isSchoolContacted: Bool?
  ) -> AreaCoachState? {
    guard let areaCoachId, !areaCoachId.isEmpty else { return isSchoolContacted == false ? .ask : nil }
    return areaCoachId == coachId && source == AreaCoachSource.coachReply.rawValue ? .answered : nil
  }

  /// The coach answered the athlete's one email but that reply was never logged.
  static func isUnloggedAnswer(_ state: AreaCoachState?, contacts: [CoachContact]) -> Bool {
    state == .answered && contacts.count == 1 && contacts[0].direction == .outbound
  }
}

enum AreaCoachRules {
  /// Sports where a "position" is usually an event or a discipline.
  private static let eventSports = "track|cross[\\s-]?country|swim|gymnast|tennis|wrestl"

  /// Whether "2028 {position}" describes a person. "2028 Shortstop" and "2028 Wrestler" do.
  /// "2028 Butterfly" and "2028 152 lbs" don't.
  static func positionNamesAthlete(sport: String?, position: String) -> Bool {
    let text = position.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.matches(#"^\d{2,}"#) { return false }
    return (sport ?? "").matches(eventSports) ? text.matches("er$") : true
  }

  private static let inlineGreeting =
    #"^(?:(?:hi|hello|hey|dear|good (?:morning|afternoon|evening))\b[^\n,:!]{0,40}|coach\b[^\n,:!]{0,40})[,:!][ \t]*"#
  private static let greetingWord = #"^(?:hi|hello|hey|dear|coach)\b"#

  /// The message with its "Coach Delgado," taken off, on its own line or not.
  static func withoutGreeting(_ body: String) -> String {
    let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
    if let greeting = text.range(of: inlineGreeting, options: [.regularExpression, .caseInsensitive]) {
      return String(text[greeting.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let lines = text.components(separatedBy: "\n")
    guard lines.count > 1 else { return text }
    let first = lines[0]
    let trimmed = first.trimmingCharacters(in: .whitespaces)
    let isGreeting = trimmed.hasSuffix(",") || trimmed.hasSuffix(":")
      ? first.count <= 40
      : first.matches(greetingWord) && trimmed.split(whereSeparator: \.isWhitespace).count <= 4
    return isGreeting
      ? lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) : text
  }

  /// Whether an edited message still says something before it asks its question. The athlete can
  /// reword the note freely, but not send the bare question.
  static func hasNoteBeforeQuestion(_ body: String) -> Bool {
    let text = withoutGreeting(body)
    guard let question = text.firstIndex(of: "?") else { return text.contains(where: \.isLetter) }
    let before = text[..<question]
    guard let end = before.lastIndex(where: { ".!\n".contains($0) }), end > before.startIndex else { return false }
    return before[..<end].contains(where: \.isLetter)
  }

  private static let year = #"(?:19|20)\d{2}\b|(?:9|10|11|12)th[- ]grade"#
  private static let classYear = #"(?:(?:rising|high school) )?(?:freshman|sophomore|junior|senior)\b(?!-)"#
  private static let opensWithAthletePattern =
    "^(?:my name is\\b|(?:i am|i['’]m) an? (?:class of )?(?:\(year)|\(classYear)))"

  /// Spots a first email that opens with the athlete instead of the program. Plain text matching
  /// on purpose: it only drives a tip, never the send.
  static func opensWithAthlete(_ body: String) -> Bool {
    withoutGreeting(body).matches(opensWithAthletePattern)
  }
}

private extension String {
  func matches(_ pattern: String) -> Bool {
    range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
  }
}
