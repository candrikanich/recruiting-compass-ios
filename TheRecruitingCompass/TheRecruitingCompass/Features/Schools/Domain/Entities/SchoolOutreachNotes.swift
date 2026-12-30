import Foundation

/// The athlete's per-school outreach answers — "why this program", "why it fits" and
/// their roster need — stored on `schools` and used to prefill the coach-outreach template
/// (`{{programNote}}` / `{{fitReason}}` / `{{rosterNeedNote}}`). Kept separate from the heavy `School` model so
/// prefill/save don't have to thread through its copy builders.
struct SchoolOutreachNotes: Decodable, Sendable, Equatable {
  var whyProgram: String?
  var fitReason: String?
  /// What the athlete saw on this school's roster. Only ever written by them, never generated.
  var rosterNeedNote: String?

  var isEmpty: Bool {
    [whyProgram, fitReason, rosterNeedNote]
      .allSatisfy { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  }

  /// Only the answers that differ from the saved ones, by column. A cleared answer is nil, which
  /// saves as null. The rest are left out, so a save after a failed load can't erase them.
  func changes(from saved: SchoolOutreachNotes) -> [String: String?] {
    [(CodingKeys.whyProgram, whyProgram, saved.whyProgram),
     (.fitReason, fitReason, saved.fitReason),
     (.rosterNeedNote, rosterNeedNote, saved.rosterNeedNote)]
      .reduce(into: [:]) { changes, answer in
        if answer.1 != answer.2 { changes.updateValue(answer.1, forKey: answer.0.rawValue) }
      }
  }

  enum CodingKeys: String, CodingKey {
    case whyProgram = "why_program"
    case fitReason = "fit_reason"
    case rosterNeedNote = "roster_need_note"
  }
}
