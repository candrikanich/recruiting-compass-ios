import Foundation

extension QuickCommunicationViewModel {
  /// One row in the "Complete your info" step — a single unresolved thing the current
  /// template needs, mapped to a consistent editor. Replaces the old scattered surfaces
  /// (inline vars panel, metrics sheet CTA, separate specificity step, two pre-send alerts).
  struct MissingInfoField: Identifiable, Equatable {
    enum Editor: Equatable { case text(multiline: Bool), boolean, metricLink, eventsLink, film, profile(ProfilePage) }
    let id: String            // token key
    let title: String
    let prompt: String
    let editor: Editor
    /// `false` for the specificity fields the athlete must answer in their own voice —
    /// a parent viewing the sheet sees them locked with an "ask the athlete" note.
    let editableByParent: Bool
    /// The message can't be sent without it.
    var isRequired = false
    /// Starter text seeded once into an untouched editor; the athlete edits it from there.
    var prefill: String?
    /// Warning shown while the editor still holds the unedited `prefill`.
    var flag: String?
    /// Answers to start from. Picking one fills the editor.
    var suggestions: [String] = []
  }
}
