import Foundation

/// Tips on a reply to a coach's text. They never hold a send, and when it's unclear they stay
/// quiet: a wrong tip is worse than a missing one.
///
/// Ported from web `domain/outreach/replyHints.ts`. Both run `coachTextReplies.hints` in
/// `message-goal-cases.json`, so change the rules on both or neither.
enum ReplyHint: String, CaseIterable, Sendable {
  case short, noNextStep, longAnswer

  var tip: String {
    switch self {
    case .short:
      return String(localized: "This is pretty short. A question or a next step gives them something to write back to.")
    case .noNextStep:
      return String(localized: "There's no next step yet. You could ask a question or suggest a time to talk.")
    case .longAnswer:
      return String(localized: "Your answer runs past two sentences. A shorter one is easier to read in a text.")
    }
  }

  /// `text` is the reply as the coach would get it. What was typed in the form only counts while
  /// it's still in there.
  static func hints(for reply: CoachTextReply, text whole: String, answers: [String: String]) -> [ReplyHint] {
    let text = whole.replacingOccurrences(of: signature, with: "", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return [] }
    // The whole text: people add a question right after their name.
    let hasNextStep = reply == .callConfirm || isNextStep(whole)
      || ["questionBack", "callTime"].contains { answers[$0].nonBlankTrimmed.map(text.contains) == true }

    var hints: [ReplyHint] = []
    if !hasNextStep {
      hints.append(wordCount(text) < shortWords ? .short : .noNextStep)
    }
    if reply == .question, isAnswerLong(text, programDetail: answers["programDetail"].nonBlankTrimmed) {
      hints.append(.longAnswer)
    }
    return hints
  }

  private static let shortWords = 12
  private static let answerSentences = 2

  private static let signature = #"\n[ \t]*[—–\-][^\n]*\s*$"#
  /// Not the one in "watch?v=1".
  private static let question = #"\?(?![\p{L}\p{N}_])"#
  /// Asked without a question mark, like "can we talk Thursday".
  private static let asking = #"(?i)\b(?:(?:can|could|would|should|will|do|are) (?:we|you|i)"#
    + #"|(?:when|what|where|who|how|which) (?:is|are|does|time))\b"#
  private static let commitment = #"(?i)\b(?:let me know|(?:i['’]?ll|i will|i['’]?m (?:going to|gonna)) "#
    + #"(?:send|call|text|email|share|check|see|reach|follow|get (?:back|you)|be (?:there|at|in touch|free))"#
    + #"|i['’]?m (?:free|available)|works for me|love to (?:talk|chat|call|visit|come|set up)"#
    + #"|(?:see you|talk) (?:then|there|soon))\b"#
  private static let thanks = #"(?i)\b(?:thanks|thank you|thx)\b"#
  private static let greeting = #"(?i)^\P{L}*(?:hey|hi|hello|good (?:morning|afternoon|evening))\b"#
  private static let greetingWords = 4
  private static let word = #"[\p{L}\p{N}]"#
  private static let sentenceEnd = #"[.!?…]["'”’)]*$"#
  /// "St.", "lbs.", "Sept.", "J." and "p.m."
  private static let abbreviation = #"(?i)^["'“‘(]*(?:st|mt|ft|in|lbs?|no|jr|sr|dr|mr|mrs|ms|vs"#
    + #"|jan|feb|mar|apr|jun|jul|aug|sept?|oct|nov|dec|(?:\p{L}\.)*\p{L})\.$"#

  private static func wordCount(_ text: String) -> Int {
    text.split(whereSeparator: \.isWhitespace).filter { String($0).matches(word) }.count
  }

  private static func isNextStep(_ text: String) -> Bool {
    text.matches(question) || text.matches(asking) || text.matches(commitment)
  }

  private static func isOpener(_ sentence: String) -> Bool {
    sentence.matches(thanks) || (sentence.matches(greeting) && wordCount(sentence) <= greetingWords)
  }

  /// The answer can be reworded, so it's what's left between the thank-you and the program line.
  private static func isAnswerLong(_ text: String, programDetail: String?) -> Bool {
    let end = programDetail.flatMap { text.range(of: $0)?.lowerBound }
    let all = sentences(String(text[..<(end ?? text.endIndex)]))
    let rest = all.filter { !isOpener($0) }
    let answer = rest.filter { !isNextStep($0) }
    // A reworded thank-you, a reworded program line, and whatever is being typed after it all
    // look like part of the answer.
    let others = (rest.count == all.count ? 1 : 0) + (end == nil ? 2 : 0)
    return answer.count > answerSentences + others
  }

  private static func sentences(_ text: String) -> [String] {
    var found: [String] = []
    for line in text.split(whereSeparator: \.isNewline) {
      var open: [String] = []
      for token in line.split(whereSeparator: \.isWhitespace).map(String.init) {
        guard !open.isEmpty || token.matches(word) else { continue }
        open.append(token)
        guard token.matches(sentenceEnd), !token.matches(abbreviation) else { continue }
        found.append(open.joined(separator: " "))
        open = []
      }
      if !open.isEmpty { found.append(open.joined(separator: " ")) }
    }
    return found
  }
}

private extension String {
  func matches(_ pattern: String) -> Bool { range(of: pattern, options: .regularExpression) != nil }
}
