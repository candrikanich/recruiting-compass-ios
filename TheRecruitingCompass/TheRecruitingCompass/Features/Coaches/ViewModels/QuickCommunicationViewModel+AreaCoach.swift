import Foundation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass",
  category: "QuickCommunicationViewModel"
)

/// What the area coach question adds to the composer: its program note, its hometown and its one rule
/// about an edited copy. Mirrors web `useQuickCommunication.ts`.
extension QuickCommunicationViewModel {
  /// The film a message starts with when the athlete asks for one: the first that works.
  var defaultFilmLink: String? {
    (savedFilms.first { $0.healthStatus == .healthy } ?? savedFilms.first)?.url
  }

  var programNoteRow: MissingInfoField {
    guard asksAreaCoach else {
      return .init(id: "programNote", title: String(localized: "Why this program?"),
        prompt: String(localized: "What draws you to this program specifically?"),
        editor: .text(multiline: true), editableByParent: false,
        prefill: MissingInfoField.programNoteStarter, flag: MissingInfoField.personalizeFlag)
    }
    // No starter text: the question only works with something the athlete actually noticed.
    return .init(id: "programNote", title: String(localized: "One true sentence about this program"),
      prompt: String(localized: "Mention something you actually saw or read about this program."),
      editor: .text(multiline: true), editableByParent: false)
  }

  // MARK: - Hometown

  static let hometownKeys = ["hometownCity", "hometownState"]

  static func hometownPrompt(_ key: String) -> String {
    key == "hometownCity"
      ? String(localized: "The town you play in or live in") : String(localized: "For example, OH")
  }

  /// Only the athlete, and only while the message is still asking for a hometown.
  var offersHometownSave: Bool {
    guard !isParent, let athleteUserId, athleteUserId == loggedBy, !writeGate.isReadOnly() else { return false }
    return missingInfoFields.contains { Self.hometownKeys.contains($0.id) && $0.editor == .text(multiline: false) }
  }

  /// Writes the typed city and state over the saved home location, keeping the rest of the address.
  /// Nothing is written when the saved one can't be loaded, or the rest would be lost.
  func saveHometownIfAsked() async {
    let isAsked = savesHometown && offersHometownSave
    // Asked for once, so a failure never holds the message.
    savesHometown = false
    hometownNotice = nil
    let city = authoredValues["hometownCity"].nonBlankTrimmed
    let state = authoredValues["hometownState"].nonBlankTrimmed
    guard isAsked, city != nil || state != nil else { return }
    do {
      var location: HomeLocation =
        try await preferenceService.fetchPreferences(category: .location, userId: athleteUserId) ?? .default
      location.city = city ?? location.city
      location.state = state ?? location.state
      _ = try await preferenceService.savePreferences(category: .location, userId: athleteUserId, data: location)
    } catch {
      logger.error("Failed to save the hometown: \(error.localizedDescription)")
      hometownNotice = String(localized: "Couldn't save your hometown. You can still use it in this message.")
      return
    }
    await loadResolverInputs()
    // The saved one is used from here on, once it has been read back. Until then the typed one stays.
    for (key, saved) in zip(Self.hometownKeys, ["city", "state"])
      where resolvedContext?.locationPrefs[saved] != nil {
      authoredValues[key] = nil
    }
  }

  var bareQuestionIssues: [PreSendIssue] {
    guard asksAreaCoach, isReworded, !AreaCoachRules.hasNoteBeforeQuestion(cleanBody) else { return [] }
    return [.init(
      kind: "noteBeforeQuestion", severity: .block,
      message: String(localized: "Add a sentence about this program before your question to send this message."))]
  }
}
