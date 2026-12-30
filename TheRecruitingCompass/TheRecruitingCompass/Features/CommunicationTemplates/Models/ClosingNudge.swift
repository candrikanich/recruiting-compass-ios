import Foundation

/// Spots a passive closing line in a message the athlete wrote and offers a question to put in its
/// place. Matching is local: the message text never leaves the composer and is never logged.
///
/// Ported from web `domain/outreach/closingNudge.ts`. The phrases and replacements are in
/// `closingNudge.json` and both apps run `closing-nudge-cases.json`; web owns both files, so change
/// them there and copy them here.
struct ClosingNudge: Equatable {
  enum Channel: String, Decodable { case email, text }

  struct Option: Equatable, Identifiable {
    let question: String
    /// The whole message, with the passive line swapped for the question.
    let text: String
    var id: String { question }
  }

  let suggestion: String
  let options: [Option]

  /// The most lines a signature takes up, so an opening "Thanks!" isn't read as one.
  private static let signatureLines = 6
  private static let closingSentences = 3

  /// Whether the last thing said before the sign-off is a question.
  static func endsWithQuestion(_ text: String) -> Bool {
    guard let rules = Rules.shared else { return false }
    let last = sentences(in: text as NSString, rules).last { sentence in
      let isName = sentence.words.split(whereSeparator: \.isWhitespace).count <= 3
        && sentence.words.rangeOfCharacter(from: CharacterSet(charactersIn: ".!?")) == nil
      return !isName
    }
    return last.map { rules.question.matches($0.words) } ?? false
  }

  /// `limit` is the longest message the channel can send, or nil for no limit.
  static func find(
    in text: String, channel: Channel, contact: ContactWindowState, limit: Int?
  ) -> ClosingNudge? {
    guard let rules = Rules.shared else { return nil }
    let message = text as NSString
    let closing = Array(sentences(in: message, rules).suffix(closingSentences))

    for (index, sentence) in closing.enumerated().reversed() {
      guard let at = rules.phrases.lazy.compactMap({ $0.firstMatch(sentence.words)?.location }).first
      else { continue }
      if closing[max(index - 1, 0)...].contains(where: { rules.question.matches($0.words) }) { return nil }

      let before = message.substring(with: NSRange(location: sentence.range.location, length: at))
      guard let lead = leadIn(before, rules) else { return nil }

      let head = message.substring(to: sentence.range.location) + lead
      let tail = message.substring(from: NSMaxRange(sentence.range))
      let options = (rules.replacements[channel.rawValue]?[contact.rawValue] ?? [])
        .map { question in
          let words = lead.hasSuffix(", ") ? question.prefix(1).lowercased() + question.dropFirst() : question
          return Option(question: question, text: head + words + tail)
        }
        .filter { option in limit.map { option.text.count <= $0 } ?? true }
      return options.isEmpty ? nil : ClosingNudge(suggestion: rules.suggestion, options: options)
    }
    return nil
  }

  /// The words before the phrase, ready to sit in front of a question.
  /// Nil when the sentence wouldn't make sense without the phrase.
  private static func leadIn(_ before: String, _ rules: Rules) -> String? {
    if before.trimmed.isEmpty { return "" }
    guard let joiner = rules.joiner.firstMatch(before) else { return nil }
    let kept = (before as NSString).substring(to: joiner.location).trimmed
    if rules.address.matches(before) { return "\(kept), " }
    return rules.leadIn.matches(before) && !rules.unsafeLeadIn.matches(kept) ? "\(kept). " : nil
  }

  // MARK: - Sentences

  private struct Sentence {
    let range: NSRange
    let words: String
  }

  /// The message's sentences, without its signature, links or contact details.
  private static func sentences(in message: NSString, _ rules: Rules) -> [Sentence] {
    // Same length as the original, so positions still line up.
    let plain = (message as String)
      .replacingOccurrences(of: "‘", with: "'").replacingOccurrences(of: "’", with: "'") as NSString
    let lines = Rules.line.allMatches(plain as String).filter { !plain.substring(with: $0).trimmed.isEmpty }
    let signOff = lines.lastIndex { rules.signOff.matches(plain.substring(with: $0).trimmed) }
    let written = signOff.map { lines.count - $0 <= signatureLines ? lines[..<$0] : lines[...] } ?? lines[...]

    return written.flatMap { line -> [Sentence] in
      var found: [Sentence] = []
      var from = line.location
      func add(to end: Int) {
        let raw = plain.substring(with: NSRange(location: from, length: end - from))
        let words = raw.trimmed
        if !words.isEmpty, !rules.contactDetail.matches(words) {
          let offset = (raw as NSString).range(of: words, options: .literal).location
          found.append(Sentence(
            range: NSRange(location: from + offset, length: (words as NSString).length), words: words))
        }
        from = end
      }
      for stop in Rules.sentenceEnd.allMatches(plain.substring(with: line)) {
        let end = line.location + NSMaxRange(stop)
        let sentence = plain.substring(with: NSRange(location: from, length: end - from))
        if !rules.abbreviation.matches(sentence) { add(to: end) }
      }
      add(to: NSMaxRange(line))
      return found
    }
  }
}

// MARK: - Rules

/// `closingNudge.json`, with its patterns compiled.
private struct Rules {
  let suggestion: String
  let replacements: [String: [String: [String]]]
  let phrases: [NSRegularExpression]
  let joiner, leadIn, unsafeLeadIn, address, signOff, contactDetail, abbreviation: NSRegularExpression
  let question = try! NSRegularExpression(pattern: #"\?[^\p{L}\p{N}]*$"#)

  static let line = try! NSRegularExpression(pattern: #"[^\n]+"#)
  static let sentenceEnd = try! NSRegularExpression(pattern: #"[.!?]+["”')\]]*(?=\s|$)"#)

  /// Nil only if the bundled file is broken, which `ClosingNudgeTests` would catch. A suggestion
  /// isn't worth a crash, so the composer goes without one.
  static let shared: Rules? = {
    guard let url = Bundle.main.url(forResource: "closingNudge", withExtension: "json")
      ?? Bundle.main.url(forResource: "closingNudge", withExtension: "json", subdirectory: "Resources"),
      let data = try? Data(contentsOf: url),
      let file = try? JSONDecoder().decode(File.self, from: data)
    else { return nil }
    return try? Rules(file)
  }()

  private struct File: Decodable {
    let suggestion: String
    let phrases: [String]
    let joiner, leadIn, unsafeLeadIn, address, signOff, contactDetail, abbreviation: String
    let replacements: [String: [String: [String]]]
  }

  private init(_ file: File) throws {
    func compile(_ pattern: String) throws -> NSRegularExpression {
      try NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }
    suggestion = file.suggestion
    replacements = file.replacements
    phrases = try file.phrases.map(compile)
    joiner = try compile(file.joiner)
    leadIn = try compile(file.leadIn)
    unsafeLeadIn = try compile(file.unsafeLeadIn)
    address = try compile(file.address)
    signOff = try compile(file.signOff)
    contactDetail = try compile(file.contactDetail)
    abbreviation = try compile(file.abbreviation)
  }
}

private extension NSRegularExpression {
  func firstMatch(_ text: String) -> NSRange? {
    firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.range
  }
  func matches(_ text: String) -> Bool { firstMatch(text) != nil }
  func allMatches(_ text: String) -> [NSRange] {
    matches(in: text, range: NSRange(text.startIndex..., in: text)).map(\.range)
  }
}

private extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
