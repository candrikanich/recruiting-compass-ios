import Foundation

/// An intro or update, whose wording adapts to the athlete's situation. The wording comes from the
/// `assembled_messages` table: a `[[flag|text]]` span there shows when the rules turn that flag on.
///
/// Ported from web `domain/outreach/assembledMessages.ts`. Both run the cases in
/// `message-goal-cases.json`, so change the rules on both or neither.
struct AssembledMessage: Equatable, Sendable {
  var subject: String
  var body: String
  var requiredVariables: [String]

  /// Values set here rather than in the template_variables registry.
  enum Key: String, CaseIterable, Sendable {
    case referred, stillLooking, noPosition, subjectAvailable, subjectTool
    case askCamps, askNeed, askCall, askFit
    case updateTopic, openFollowUp, openReconnect
    case newResults, newFilm, newGrades, newPosition
    case showNumbers, showGpa, showTest, showFilm
    case askLater, askRecruiting, askAnotherLook, askNext
  }

  struct Wording: Equatable, Sendable {
    var values: [Key: String]
    /// Blanks that hold the send in this situation, on top of the message's own.
    var required: [String]
  }

  /// The message with this situation's wording settled. What's left is an ordinary template:
  /// spans and tokens that depend on saved or typed details stay.
  func settled(_ wording: Wording) -> AssembledMessage {
    func settle(_ text: String) -> String {
      let spans = Self.replacing(#"\[\[(\w+)\|([\s\S]*?)\]\]"#, in: text) { groups in
        guard let key = Key(rawValue: groups[1]) else { return groups[0] }
        return wording.values[key] == nil ? "" : groups[2]
      }
      return Self.replacing(#"\{\{(\w+)\}\}"#, in: spans) { groups in
        Key(rawValue: groups[1]).flatMap { wording.values[$0] } ?? groups[0]
      }
    }
    return AssembledMessage(
      subject: settle(subject), body: settle(body), requiredVariables: requiredVariables + wording.required)
  }

  private static func replacing(
    _ pattern: String, in text: String, with replacement: ([String]) -> String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    var result = text
    // Right-to-left so each replacement never shifts an as-yet-unprocessed range.
    for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
      guard let range = Range(match.range, in: result) else { continue }
      let groups = (0..<match.numberOfRanges).map { index in
        Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
      }
      result.replaceSubrange(range, with: replacement(groups))
    }
    return result
  }

  private static func has(_ values: [String: String], _ key: String) -> Bool {
    !(values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  private static func turnedOn(_ flags: [Key: Bool]) -> [Key: String] {
    flags.filter(\.value).mapValues { _ in "yes" }
  }
}

// MARK: - Intro

extension AssembledMessage {
  struct IntroSituation: Equatable, Sendable {
    /// 9–12, with graduates counted as 12. Nil without a graduation year.
    let grade: Int?
    let division: String?
    /// The coach isn't allowed to reply yet.
    let beforeContactDate: Bool
    let referred: Bool

    fileprivate var ask: Key {
      // Without both, we can't tell whether the coach may reply or take a call.
      guard let grade, let division, !division.isEmpty else { return .askFit }
      if beforeContactDate { return .askCamps }
      if grade >= 12 { return .askNeed }
      return grade == 11 ? .askCall : .askFit
    }
  }

  static func introWording(_ situation: IntroSituation, resolved: [String: String]) -> Wording {
    let ask = situation.ask
    let referred = situation.referred
    let senior = ask == .askNeed
    return Wording(
      values: turnedOn([
        ask: true,
        .referred: referred,
        .stillLooking: senior,
        .noPosition: !senior && !has(resolved, "position"),
        .subjectAvailable: senior && !referred,
        .subjectTool: !senior && !referred && has(resolved, "carryingTool")
      ]),
      // "A need at my position" can't be answered without one.
      required: (referred ? ["referrerName"] : []) + (senior ? ["position"] : []))
  }
}

// MARK: - Update

extension AssembledMessage {
  /// In the order the subject lists them.
  enum UpdateItem: String, CaseIterable, Sendable {
    case results, film, grades, position

    fileprivate var required: [String] {
      switch self {
      case .results: return ["updateHook"]
      case .film: return ["filmLink", "filmDescription"]
      case .grades: return ["academicNote"]
      case .position: return ["roleChange"]
      }
    }
  }

  enum UpdateOpening: String, Sendable {
    case followUp, reconnect
  }

  struct UpdateSituation: Equatable, Sendable {
    /// An empty set leaves no blank to hold the send, so the picker has to.
    let items: Set<UpdateItem>
    let opening: UpdateOpening?
    let beforeContactDate: Bool
  }

  private static let reconnectDays = 180

  /// - Parameter contacts: Contacts with this coach, newest first.
  static func updateOpening(contacts: [CoachContact], today: String) -> UpdateOpening? {
    let past = CoachContact.past(contacts, today: today)
    guard let last = past.first else { return nil }
    // "We connected a while back" isn't true of a coach who never answered.
    let connected = past.contains { $0.direction == .inbound || $0.isCallOrVisit }
    if connected, let days = MessageGoal.daysBetween(last.date, today), days >= reconnectDays { return .reconnect }
    return last.direction == .outbound && last.type == .email ? .followUp : nil
  }

  static func updateWording(_ situation: UpdateSituation, resolved: [String: String]) -> Wording {
    let ticked = UpdateItem.allCases.filter(situation.items.contains)
    let opening = situation.opening

    let ask: Key
    if situation.beforeContactDate {
      ask = .askLater
    } else if opening == .reconnect {
      ask = .askAnotherLook
    } else {
      ask = opening == .followUp && has(resolved, "gradYear") ? .askRecruiting : .askNext
    }

    var values = turnedOn([
      .openFollowUp: opening == .followUp,
      .openReconnect: opening == .reconnect,
      .newResults: ticked.contains(.results),
      .newFilm: ticked.contains(.film),
      .newGrades: ticked.contains(.grades),
      .newPosition: ticked.contains(.position),
      .showNumbers: ticked.contains(.results) && has(resolved, "metrics"),
      .showGpa: ticked.contains(.grades) && has(resolved, "gpaUnweighted"),
      .showTest: ticked.contains(.grades) && has(resolved, "testScore"),
      .showFilm: !ticked.contains(.film),
      ask: true
    ])
    if !ticked.isEmpty { values[.updateTopic] = "New \(list(ticked.map(\.rawValue)))" }
    return Wording(
      values: values, required: ticked.flatMap(\.required) + (ask == .askRecruiting ? ["position"] : []))
  }

  /// Part of an English message, so not the phone's own list style, which adds a serial comma.
  private static func list(_ words: [String]) -> String {
    guard let last = words.last, words.count > 1 else { return words.first ?? "" }
    return "\(words.dropLast().joined(separator: ", ")) and \(last)"
  }
}
