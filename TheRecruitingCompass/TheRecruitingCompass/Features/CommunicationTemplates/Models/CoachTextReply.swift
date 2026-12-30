import Foundation

/// Answers to a coach who texted first: which library text each scenario uses.
///
/// Ported from web `domain/outreach/coachTextReplies.ts`. Both run `coachTextReplies` in
/// `message-goal-cases.json`, so change the rules on both or neither.
enum CoachTextReply: String, CaseIterable, Sendable {
  case interest, question, callConfirm, callAlternative, invite

  var slug: String {
    switch self {
    case .interest: return "text-reply-interest"
    case .question: return "text-reply-question"
    case .callConfirm: return "text-reply-call-confirm"
    case .callAlternative: return "text-reply-call-alternative"
    case .invite: return "text-reply-invite"
    }
  }

  /// The `callTime` answer. Empty until all three are there, so a coach never has to guess the
  /// day or the time zone.
  static func callTime(day: String, time: String, zone: String) -> String {
    let parts = [day, time, zone].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    guard parts.allSatisfy({ !$0.isEmpty }) else { return "" }
    return "\(parts[0]) at \(parts[1]) \(parts[2])"
  }

  private static let sameTextWindow: TimeInterval = 7 * 86_400

  /// True when the text being answered is already in the history: a recent one from this coach
  /// that nobody has written back to.
  static func isAlreadyLogged(in contacts: [Interaction], now: Date) -> Bool {
    let past = contacts.filter { $0.displayDate <= now }
    guard let text = past.filter({ $0.type == .text && $0.direction == .inbound }).map(\.displayDate).max(),
          now.timeIntervalSince(text) < sameTextWindow else { return false }
    return !past.contains {
      $0.direction == .outbound && [.text, .email].contains($0.type) && $0.displayDate >= text
    }
  }
}
