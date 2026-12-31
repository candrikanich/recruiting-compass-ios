import Foundation
import Supabase

/// What a family talks through before paying for a camp or showcase. The answers are theirs: nothing here scores them
/// or says whether to go. Mirrors web `domain/events/worthItQuestions.ts`; the keys are the ones saved.
enum WorthItQuestion: String, CaseIterable, Identifiable {
  case coaches, level, ready, cost, alternatives

  var id: String { rawValue }

  var question: String {
    switch self {
    case .coaches: String(localized: "Are coaches from your target schools confirmed, or only advertised?")
    case .level: String(localized: "Does the level fit where you are right now?")
    case .ready: String(localized: "Are your numbers and video ready to be seen?")
    case .cost: String(localized: "What will it cost in total, including travel?")
    case .alternatives:
      String(localized: "Would a school's own camp, or your regular team or travel play, serve you better?")
    }
  }

  var hint: String {
    switch self {
    case .coaches: String(localized: "If the event only says a school was invited, ask the organizer.")
    case .level: String(localized: "Ask your coach, or someone who has been before.")
    case .ready: String(localized: "Are your results recent, and does your video link work?")
    case .cost: String(localized: "Add up the entry fee, travel, food and a place to stay.")
    case .alternatives: String(localized: "Think about what else you could do with the time and money.")
    }
  }
}

/// Answers by question. A missing one is unanswered.
typealias WorthItAnswers = [WorthItQuestion: String]

enum WorthIt {
  /// Counted the way the web form counts. Five full answers stay well inside the column's size limit.
  static let answerMax = 1000

  /// Visits and games are with one school, so there's nothing to weigh up.
  static func isAsked(forEventType type: String) -> Bool { ["showcase", "camp", "tournament"].contains(type) }

  /// Reads the saved column. Anything that isn't one of our answers is left out.
  static func answers(in saved: AnyJSON?) -> WorthItAnswers {
    guard case .object(let values)? = saved else { return [:] }
    return WorthItQuestion.allCases.reduce(into: [:]) { answers, question in
      if case .string(let answer)? = values[question.rawValue], !answer.isEmpty { answers[question] = answer }
    }
  }

  /// The answers that differ from what was loaded. Blank means cleared.
  static func changes(from loaded: WorthItAnswers, to typed: WorthItAnswers) -> WorthItAnswers {
    WorthItQuestion.allCases.reduce(into: [:]) { changes, question in
      let answer = (typed[question] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      if answer != loaded[question] ?? "" { changes[question] = answer }
    }
  }

  /// The column to save: the latest saved one with only our changes on top, so another family member's answers, and
  /// keys from a newer app, are kept. Null once nothing is left.
  static func merged(_ changes: WorthItAnswers, into latest: AnyJSON?) -> AnyJSON {
    var values: [String: AnyJSON] = [:]
    if case .object(let saved)? = latest { values = saved }
    for (question, answer) in changes {
      if answer.isEmpty {
        values.removeValue(forKey: question.rawValue)
      } else {
        values[question.rawValue] = .string(answer)
      }
    }
    return values.isEmpty ? .null : .object(values)
  }

  /// Questions we answered that someone else also answered, differently, since we loaded.
  static func conflicts(loaded: WorthItAnswers, latest: WorthItAnswers, changes: WorthItAnswers) -> [WorthItQuestion] {
    WorthItQuestion.allCases.filter { question in
      guard let ours = changes[question] else { return false }
      let theirs = latest[question] ?? ""
      return theirs != loaded[question] ?? "" && theirs != ours
    }
  }

  static func clamped(_ answer: String) -> String {
    guard answer.utf16.count > answerMax else { return answer }
    var kept = answer
    while kept.utf16.count > answerMax { kept.removeLast() }
    return kept
  }
}
