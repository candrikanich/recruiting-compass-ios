import Foundation

/// The wording for a message sent ahead of an event. The words themselves come from `assembled_messages`.
///
/// Ported from web `domain/outreach/eventIntro.ts`. Both run the cases in `event-intro-cases.json`, so change the
/// rules on both or neither.
struct EventIntroSituation: Equatable, Sendable {
  let attendance: SchoolAttendance
  /// Whether the coach may reply yet.
  let contact: ContactStatus
  /// The athlete has already been in touch with this coach.
  let followUp: Bool

  fileprivate var closing: [AssembledMessage.Key] {
    switch (attendance, contact) {
    case (.unknown, .before): [.askAttendingLater]
    case (.unknown, .unknown): [.askAttending]
    case (.unknown, .open): [.askAttending, .sayHello]
    case (_, .before): [.askLater]
    case (_, .unknown): [.askTalkIfAble]
    case (_, .open): [.askTalk]
    }
  }
}

extension CoachContact {
  /// An email from a coach the athlete never answered isn't an introduction.
  static func hasReachedOut(_ contacts: [CoachContact], today: String) -> Bool {
    past(contacts, today: today).contains { $0.direction == .outbound || $0.isCallOrVisit }
  }
}

extension AssembledMessage {
  static func eventIntroWording(_ situation: EventIntroSituation, resolved: [String: String]) -> Wording {
    let noun = AthleteNoun.noun(sport: resolved["sport"], position: resolved["position"])
    let gradYear = resolved["gradYear"] ?? ""
    let role = [gradYear, noun].filter { !$0.isEmpty }.joined(separator: " ")
    // "Student-athlete" tells a coach nothing in a subject line.
    let subjectRole = noun == AthleteNoun.unknown ? gradYear : role

    var flags = situation.closing + [situation.followUp ? .sharesUpdate : .firstContact]
    if situation.attendance == .confirmed { flags.append(.schoolConfirmed) }
    if situation.attendance == .expected { flags.append(.schoolExpected) }
    var values = Dictionary(uniqueKeysWithValues: flags.map { ($0, "yes") })
    if !situation.followUp { values[.athleteRole] = AthleteNoun.withArticle(role) }
    if !subjectRole.isEmpty { values[.subjectRole] = subjectRole }
    return Wording(
      values: values,
      // The sentence about the school can't lose its name.
      required: [situation.followUp ? "updateHook" : "programNote"] + (situation.attendance == .unknown ? [] : ["schoolName"]),
      drop: situation.followUp ? ["highSchool", "gpaUnweighted"] : [])
  }
}

/// What to call an athlete in a sentence: "SS/3B", "freestyle swimmer", "wrestler". Ported from web
/// `domain/outreach/athleteNoun.ts`, and part of an English message, so never translated.
enum AthleteNoun {
  static let unknown = "student-athlete"

  /// Sports whose positions are events, so the person needs a word of their own.
  private static let person = ["Swimming": "swimmer", "Gymnastics": "gymnast", "Tennis": "tennis athlete"]
  /// Sports with one name for everyone. A saved weight class isn't a position.
  private static let onlyName = ["Wrestling": "wrestler", "Golf": "golfer", "Rowing": "rower", "Cross Country": "runner"]
  private static let peopleWords = ["Offensive Line": "offensive lineman", "Defensive Line": "defensive lineman"]

  /// - Parameter position: As resolved for a message, such as "SS/3B" or "Freestyle".
  static func noun(sport: String?, position: String?) -> String {
    if let name = onlyName[sport ?? ""] { return name }
    let person = person[sport ?? ""]
    let positions = (position ?? "").split(separator: "/")
      .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    guard !positions.isEmpty else { return person ?? unknown }
    if positions.allSatisfy(isCode) { return positions.joined(separator: "/") }

    func isEvent(_ position: String) -> Bool { person != nil && position != "Diver" }
    let events = positions.filter(isEvent).map { $0.lowercased() }
    let roles = positions.filter { !isEvent($0) }.map { peopleWords[$0] ?? (isCode($0) ? $0 : $0.lowercased()) }
    let swims = events.isEmpty ? [] : ["\(events.joined(separator: " and ")) \(person ?? "")"]
    return (swims + roles).joined(separator: " and ")
  }

  /// "a wrestler", "an outfielder", "an SS": by sound, not spelling.
  static func withArticle(_ noun: String) -> String {
    let isSpelledOut = matches("^[A-Z0-9]{2}|^[A-Z0-9](?![a-z])", noun)
    // Letters whose names start with a vowel sound: "an SS", "an OF", "an RHP".
    let isVowelSound = matches(isSpelledOut ? "^[AEFHILMNORSX]" : "^(?:[aeio]|un)", noun)
    return "\(isVowelSound ? "an" : "a") \(noun)"
  }

  private static func isCode(_ position: String) -> Bool { matches("^[A-Z0-9]{1,3}$", position) }

  private static func matches(_ pattern: String, _ text: String) -> Bool {
    text.range(of: pattern, options: .regularExpression) != nil
  }
}
