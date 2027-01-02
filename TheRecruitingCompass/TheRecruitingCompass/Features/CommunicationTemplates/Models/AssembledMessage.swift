import Foundation

/// An intro, the area coach question or an update, whose wording adapts to the athlete's situation. The wording comes from the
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
    case referred, stillLooking, noPosition, subjectRole, standout, hasSnapshot, callTimes
    case askCamps, askInfo, askCampDates, askEvent, askPosition, askNeed, askCall, askFit
    case updateTopic, openFollowUp, openReconnect
    case newResults, newFilm, newGrades, newPosition
    case showNumbers, showGpa, showTest, showFilm
    case askLater, askRecruiting, askAnotherLook, askNext
    case athleteRole, firstContact, sharesUpdate, schoolConfirmed, schoolExpected
    case askTalk, askTalkIfAble, askAttending, askAttendingLater, sayHello
    case subjectPosition, subjectRecruit, subjectEvent, askArea, askStaff, staffPosition, yearAndPosition, showVideo
  }

  struct Wording: Equatable, Sendable {
    var values: [Key: String]
    /// Blanks that hold the send in this situation, on top of the message's own.
    var required: [String]
    /// Gates to leave out though they may have a value: details of an event this message isn't about.
    var drop: Set<String> = []
  }

  /// The message with this situation's wording settled. What's left is an ordinary template:
  /// spans and tokens that depend on saved or typed details stay.
  func settled(_ wording: Wording) -> AssembledMessage {
    func settle(_ text: String) -> String {
      let spans = Self.replacing(#"\[\[(\w+)\|([\s\S]*?)\]\]"#, in: text) { groups in
        if wording.drop.contains(groups[1]) { return "" }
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
  /// The closing requests an athlete can choose from.
  enum IntroAsk: String, CaseIterable, Sendable {
    case call, event, info, fit
  }

  struct IntroSituation: Equatable, Sendable {
    /// 9–12, with graduates counted as 12. Nil without a graduation year.
    var grade: Int?
    /// Whether the coach may reply yet.
    var contact: ContactStatus = .unknown
    var referred = false
    /// The athlete's pick. Nil to use the one that suits them.
    var ask: IntroAsk?
    /// There's an upcoming event to invite the coach to.
    var hasEvent = false
    /// Ready to read, from `CallWindow.text(for:timeZone:)`. Blank for none.
    var callTimes = ""
    /// The athlete's pick for the subject. Nil for the usual one, "" for none.
    var standout: String?

    /// Never a call unless we know the coach can take one. The athlete can still pick it.
    var closing: IntroAsk {
      if let ask { return ask }
      guard contact == .open, let grade else { return hasEvent ? .event : .info }
      return grade == 11 ? .call : .fit
    }

    fileprivate var isSenior: Bool { (grade ?? 0) >= 12 && contact != .before }
  }

  /// What leads the subject unless the athlete picks something else.
  static func usualStandout(_ situation: IntroSituation, resolved: [String: String]) -> String {
    if situation.referred {
      return has(resolved, "referrerName") ? "Referred by \(resolved["referrerName"] ?? "")" : ""
    }
    return situation.isSenior ? "Still available" : resolved["carryingTool"] ?? ""
  }

  static func introWording(_ situation: IntroSituation, resolved: [String: String]) -> Wording {
    let ask = situation.closing
    let referred = situation.referred
    let senior = situation.isSenior
    let hasPosition = has(resolved, "position")
    let closing: Key
    switch ask {
    case .call: closing = .askCall
    case .event: closing = .askEvent
    case .info:
      closing = situation.contact == .before
        ? .askCamps : has(resolved, "questionnaireNote") ? .askCampDates : .askInfo
    case .fit: closing = senior ? .askNeed : hasPosition ? .askPosition : .askFit
    }
    // "A need at my position" can't be answered without one.
    let needsPosition = closing == .askNeed

    var values = turnedOn([
      closing: true,
      .referred: referred,
      .stillLooking: senior,
      .noPosition: !hasPosition && !needsPosition,
      .hasSnapshot: ["metrics", "gpaUnweighted", "testScore"].contains { has(resolved, $0) }
    ])
    let role = ["gradYear", "position"].compactMap { resolved[$0] }.filter { !$0.isEmpty }.joined(separator: " ")
    let standout = situation.standout ?? usualStandout(situation, resolved: resolved)
    if !role.isEmpty { values[.subjectRole] = role }
    if !standout.isEmpty { values[.standout] = standout }
    if ask == .call, !situation.callTimes.isEmpty { values[.callTimes] = situation.callTimes }
    return Wording(
      values: values,
      required: (referred ? ["referrerName"] : []) + (needsPosition ? ["position"] : [])
        + (ask == .event ? ["eventName"] : []),
      drop: ask == .event ? [] : ["eventLocation", "eventDates"])
  }
}

// MARK: - Area coach

extension AssembledMessage {
  /// `area` names the athlete's hometown. `staff` suits a program with few coaches.
  enum AreaCoachQuestion: String, CaseIterable, Sendable {
    case area, staff
  }

  static func areaCoachWording(
    question: AreaCoachQuestion, includeVideo: Bool, resolved: [String: String]
  ) -> Wording {
    let hasPosition = has(resolved, "position")
    let namesAthlete = hasPosition
      && AreaCoachRules.positionNamesAthlete(sport: resolved["sport"], position: resolved["position"] ?? "")
    let asksArea = question == .area
    return Wording(
      values: turnedOn([
        .subjectPosition: namesAthlete,
        .subjectRecruit: !namesAthlete,
        .subjectEvent: hasPosition && !namesAthlete,
        .askArea: asksArea,
        .askStaff: !asksArea,
        .staffPosition: !asksArea && hasPosition,
        .yearAndPosition: hasPosition && has(resolved, "gradYear"),
        .showVideo: includeVideo
      ]),
      required: (asksArea ? ["hometownCity", "hometownState"] : []) + (includeVideo ? ["filmLink"] : []))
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
