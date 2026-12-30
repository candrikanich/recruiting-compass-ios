import Foundation

/// First texts and direct messages: the closing questions an athlete can start from, and what to look
/// at before sending. Nothing here blocks a send.
///
/// Ported from web `domain/outreach/firstContact.ts`. Both run `first-contact-cases.json`, so change
/// the rules on both or neither.
enum FirstContact {
  enum Channel: String, Decodable, Sendable { case text, dm }

  /// What the profile holds. A blank one isn't expected in the message.
  struct Identity: Decodable, Equatable {
    let name, gradYear, position, city: String
  }

  /// Closing questions to start from. The first is filled in until the athlete picks or writes another.
  static func closingStarters(channel: Channel, canCall: Bool, schoolName: String) -> [String] {
    let school = Optional(schoolName).nonBlankTrimmed ?? "your school"
    return (channel == .text && canCall ? ["Would a call work better this week?"] : []) + [
      "What do you look for most when you recruit someone like me?",
      "What should I work on now if I want to compete at \(school)?",
      "What's the best way to get to know your program from here?",
      "Is there a camp or event where I could meet your staff this year?"
    ]
  }

  static func issues(body: String, identity: Identity) -> [PreSendIssue] {
    var issues: [PreSendIssue] = []
    let missing = missingIdentity(in: body, identity)
    if !missing.isEmpty {
      issues.append(.init(
        kind: "identityMissing", severity: .warn,
        message: String(localized: """
          Your first sentence doesn't say \(either(missing)). Coaches need that to know who's writing.
          """)))
    }
    if !ClosingNudge.endsWithQuestion(body) {
      issues.append(.init(
        kind: "noClosingQuestion", severity: .warn,
        message: String(localized: "End with one question. It gives the coach something specific to answer.")))
    }
    if asksForOffer(body) {
      issues.append(.init(
        kind: "asksForOffer", severity: .warn,
        message: String(localized: """
          This asks for an offer or scholarship. In a first message, ask about the program or a next step instead.
          """)))
    }
    return issues
  }

  // MARK: - Asking for an offer

  private static let noun = "(?:offers?|scholarships?)"
  /// "A school that offers nursing" is about the school, not a request.
  private static let aFewWords = #"(?:(?!(?:that|which|who|where) )[\p{L}%\d-]+ ){0,3}"#
  /// A spot on the team. One at a camp is fine to ask for.
  private static let spot =
    #"(?:(?:roster|team|class) spot|spot (?:on|in) (?:your|the) (?:[\p{L}\d]+ )?(?:roster|team|class))"#
  /// An offer the athlete already has is news, not a request.
  private static let notMine = #"(?!\s+(?:from|at)\s+(?!you))"#
  /// Someone asking the coach for an offer or scholarship.
  private static let directAsks = [
    #"\b(?:offer|give|get|send|consider)(?:ing)? me (?:for )?\#(aFewWords)(?:\#(noun)|\#(spot))\b"#,
    #"\b(?:can|could|may|do|will|would) i (?:please |still )?(?:get|have|earn|receive) (?:an?|any) "#
      + #"\#(aFewWords)\#(noun)\b\#(notMine)"#,
    #"\bi(?:'m| am| would|'d)? (?:really )?(?:want|need|like|hope|hoping|looking|asking)"#
      + #"(?: for| to (?:get|earn|have|receive))? (?:an?|any) \#(aFewWords)\#(noun)\b\#(notMine)"#,
    #"\b(?:do you (?:still )?have|are you (?:still )?(?:giving|offering)|is there|are there) (?:an?|any)? ?"#
      + #"\#(aFewWords)(?:scholarships?|offers)\b\#(notMine)[^.!?\n]*\?"#
  ]

  static func asksForOffer(_ text: String) -> Bool {
    let plain = straight(text).replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
    return directAsks.contains { matches($0, in: plain) }
  }

  // MARK: - Who's writing

  /// Long enough for a greeting and the longest identity sentence.
  private static let openingLength = 250

  /// What the opening leaves out, out of what the profile holds.
  private static func missingIdentity(in body: String, _ identity: Identity) -> [String] {
    let opening = String(straight(body).prefix(openingLength))
    let year = identity.gradYear
    func label(_ label: String, for value: String, unless isThere: Bool) -> String? {
      Optional(value).nonBlankTrimmed == nil || isThere ? nil : label
    }
    return [
      label(String(localized: "your name"), for: identity.name, unless: says(identity.name, in: opening)),
      label(
        String(localized: "grad year"), for: year,
        unless: says(year, in: opening) || says("'\(year.suffix(2))", in: opening)),
      label(
        String(localized: "position/event"), for: identity.position,
        unless: saysPosition(identity.position, in: opening)),
      label(String(localized: "hometown"), for: identity.city, unless: says(identity.city, in: opening))
    ].compactMap { $0 }
  }

  /// Whole words only: "SS" isn't in "class".
  private static func says(_ value: String, in opening: String) -> Bool {
    let words = straight(value).trimmingCharacters(in: .whitespacesAndNewlines)
    return matches(
      #"(?<![\p{L}\p{N}])\#(NSRegularExpression.escapedPattern(for: words))(?![\p{L}\p{N}])"#, in: opening)
  }

  /// "SS/3B" counts when either one is there.
  private static func saysPosition(_ position: String, in opening: String) -> Bool {
    says(position, in: opening)
      || position.split(whereSeparator: { "/,".contains($0) })
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .contains { $0.count > 1 && says($0, in: opening) }
  }

  private static func either(_ words: [String]) -> String {
    guard let last = words.last, words.count > 1 else { return words.first ?? "" }
    return String(localized: "\(words.dropLast().joined(separator: ", ")) or \(last)")
  }

  private static func straight(_ text: String) -> String {
    text.replacingOccurrences(of: "[‘’]", with: "'", options: .regularExpression)
  }

  private static func matches(_ pattern: String, in text: String) -> Bool {
    text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
  }
}
