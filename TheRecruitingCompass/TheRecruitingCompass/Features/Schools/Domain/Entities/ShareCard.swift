import Foundation

/// Offer / commitment share card: what goes on it and how text fits. Mirrors web `utils/shareCard.ts`.
/// Deliberately a short allowlist (athlete name, school, sport, grad year): the card is meant to be
/// posted publicly by a possibly-minor athlete, so contact info, scores, coaches and other schools never appear.
enum ShareCardKind: String, Sendable {
  case offer
  case commitment

  /// Only an offer or a commitment can be shared; every other status (including unknown) yields no card.
  init?(status: SchoolStatus) {
    switch status {
    case .offerReceived: self = .offer
    case .committed: self = .commitment
    default: return nil
    }
  }

  init?(statusRawValue: String) {
    guard let status = SchoolStatus(rawValue: statusRawValue) else { return nil }
    self.init(status: status)
  }

  var headline: String {
    switch self {
    case .offer: return "Received an offer from"
    case .commitment: return "Committed to"
    }
  }

  var sheetTitle: String {
    switch self {
    case .offer: return "Share this offer"
    case .commitment: return "Share this commitment"
    }
  }

  var entryPointCopy: String {
    switch self {
    case .offer: return "An offer! Share the news as an image."
    case .commitment: return "Committed! Share the news as an image."
    }
  }
}

struct ShareCardContent: Equatable, Sendable {
  let kind: ShareCardKind
  let schoolName: String
  let schoolInitials: String
  let athleteName: String
  /// "Soccer · Class of 2027"; missing parts are dropped, empty when neither is known.
  let details: String

  var headline: String { kind.headline }

  init(kind: ShareCardKind, schoolName: String, athleteName: String, sport: String?, graduationYear: Int?) {
    let trimmedSchool = schoolName.trimmingCharacters(in: .whitespacesAndNewlines)
    let sportPart = sport?.trimmingCharacters(in: .whitespacesAndNewlines)
    let yearPart = graduationYear.flatMap { $0 > 0 ? "Class of \($0)" : nil }
    self.kind = kind
    self.schoolName = trimmedSchool
    self.schoolInitials = Self.initials(for: trimmedSchool)
    self.athleteName = athleteName.trimmingCharacters(in: .whitespacesAndNewlines)
    self.details = [sportPart, yearPart].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
  }

  private static let minorWords: Set<String> = ["of", "the", "at", "and", "&", "in", "for"]

  static func initials(for name: String) -> String {
    let letters = name.split(whereSeparator: \.isWhitespace)
      .filter { !minorWords.contains($0.lowercased()) }
      .compactMap { $0.first.map { String($0).uppercased() } }
      .joined()
    let capped = String(letters.prefix(3))
    return capped.isEmpty ? "?" : capped
  }
}

/// Whose name goes on the card. A parent is never the athlete: they get the athlete they are viewing, or
/// nothing, and never their own name. Only a signed-in player's own name is used directly.
enum ShareCardAthleteName {
  static func resolve(role: UserRole?, ownName: String?, selectedAthleteName: String?) -> String {
    let name = role == .player ? ownName : selectedAthleteName
    return name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
  }

  /// Whose player details supply sport and class year; same rule as the name, so a parent's own profile is never read.
  static func userId(role: UserRole?, ownId: String?, selectedAthleteUserId: String?) -> String? {
    role == .player ? ownId : selectedAthleteUserId
  }
}

/// Largest font size (start down to min) at which text fits one line, else two balanced lines; at the minimum
/// size overflow is cut with an ellipsis so it can never spill off the card. Port of web `fitText`.
enum ShareCardTextFit {
  struct Result: Equatable {
    let size: CGFloat
    let lines: [String]
  }

  static func fit(
    _ text: String,
    maxWidth: CGFloat,
    start: CGFloat,
    min: CGFloat,
    step: CGFloat = 4,
    measure: (String, CGFloat) -> CGFloat
  ) -> Result {
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    var size = start
    while size >= min {
      if measure(text, size) <= maxWidth { return Result(size: size, lines: [text]) }
      if let split = balancedSplit(words, width: { measure($0, size) }),
         split.allSatisfy({ measure($0, size) <= maxWidth }) {
        return Result(size: size, lines: split)
      }
      size -= step
    }
    return Result(size: min, lines: truncateToTwoLines(words) { measure($0, min) <= maxWidth })
  }

  private static func balancedSplit(_ words: [String], width: (String) -> CGFloat) -> [String]? {
    guard words.count >= 2 else { return nil }
    var best: [String]?
    var bestWidest = CGFloat.infinity
    for index in 1..<words.count {
      let first = words[..<index].joined(separator: " ")
      let second = words[index...].joined(separator: " ")
      let widest = Swift.max(width(first), width(second))
      if widest < bestWidest {
        bestWidest = widest
        best = [first, second]
      }
    }
    return best
  }

  private static func truncateToTwoLines(_ words: [String], fits: (String) -> Bool) -> [String] {
    var lines: [String] = []
    var rest = words[...]
    while !rest.isEmpty && lines.count < 2 {
      let isLast = lines.count == 1
      var take = 0
      while take < rest.count && fits(rest.prefix(take + 1).joined(separator: " ")) { take += 1 }
      if take == 0 || (isLast && take < rest.count) {
        lines.append(ellipsize(rest.joined(separator: " "), fits: fits))
        return lines
      }
      lines.append(rest.prefix(take).joined(separator: " "))
      rest = rest.dropFirst(take)
    }
    return lines
  }

  private static func ellipsize(_ text: String, fits: (String) -> Bool) -> String {
    var cut = text.count
    while cut > 0 {
      let candidate = text.prefix(cut).trimmingCharacters(in: .whitespaces) + "…"
      if fits(candidate) { return candidate }
      cut -= 1
    }
    return "…"
  }
}

/// `share_card_generated` with `{ kind, action }` only (same as web): no names, ids or schools.
enum ShareCardAnalytics {
  enum Action: String, Sendable {
    case download
    case share
  }

  static func properties(kind: ShareCardKind, action: Action) -> [String: Any] {
    ["kind": kind.rawValue, "action": action.rawValue]
  }

  static func generated(kind: ShareCardKind, action: Action) {
    Analytics.capture("share_card_generated", properties: properties(kind: kind, action: action))
  }
}
