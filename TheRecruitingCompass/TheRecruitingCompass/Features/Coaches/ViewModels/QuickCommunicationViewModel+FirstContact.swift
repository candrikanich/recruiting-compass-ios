import Foundation

/// Where a missing profile detail is edited.
enum ProfilePage: String, Identifiable, CaseIterable {
  case name, basics, athletics, academics, homeLocation
  var id: Self { self }
}

/// What a first text or direct message adds to the composer. Mirrors web `useQuickCommunication.ts`
/// and `missingInfo.ts`.
extension QuickCommunicationViewModel {
  /// Longest direct message Instagram accepts.
  static let directMessageLimit = 1000

  var isFirstContact: Bool { !closingStarters.isEmpty }

  var instagramHandle: String? {
    coach.contactInstagram.map { $0.hasPrefix("@") ? String($0.dropFirst()) : $0 }
  }

  var instagramURL: URL? {
    instagramHandle.flatMap { CommunicationType.instagram($0).url(for: $0) }
  }

  /// Longest message this channel can send; nil for email, which has no limit.
  var bodyLimit: Int? {
    switch channel {
    case .email: return nil
    case .text: return Self.textLimit
    case .dm: return Self.directMessageLimit
    }
  }

  var firstContactIssues: [PreSendIssue] {
    guard isFirstContact else { return [] }
    let values = resolvedValues()
    return FirstContact.issues(body: cleanBody, identity: .init(
      name: values["playerName"] ?? "", gradYear: values["gradYear"] ?? "",
      position: values["position"] ?? "", city: values["hometownCity"] ?? ""))
  }

  var closingQuestionRow: MissingInfoField {
    MissingInfoField(
      id: "questionBack", title: String(localized: "Your closing question"),
      prompt: String(localized: "Pick one to start from, or write your own."),
      editor: .text(multiline: true), editableByParent: true,
      prefill: closingStarters.first, suggestions: closingStarters)
  }

  /// Profile details this message would use and doesn't have, each with the page it's edited on.
  func profileGapRows(label: (String) -> String) -> [MissingInfoField] {
    guard isFirstContact else { return [] }
    let values = resolvedValues()
    // The city and state share a phrase in the message but are saved apart.
    let keys = referencedVariables.map(\.key).flatMap { $0 == "hometown" ? ["hometownCity", "hometownState"] : [$0] }
    let pages: [String: ProfilePage] = [
      "playerName": .name, "gradYear": .basics, "position": .athletics, "videoLink": .athletics,
      "hometownCity": .homeLocation, "hometownState": .homeLocation
    ]
    return keys.compactMap { key in
      guard let page = pages[key], values[key].nonBlankTrimmed == nil else { return nil }
      return MissingInfoField(
        id: key, title: label(key),
        prompt: key == "videoLink"
          ? String(localized: "Add a link in your profile. \(VideoLink.lengthTip)")
          : String(localized: "Add this in your profile"),
        // A name belongs to the athlete's own account, so a parent has no page to change it on.
        editor: .profile(page), editableByParent: page != .name)
    }
  }

  /// Optional rows, without the profile details the readiness check above the form already asks for.
  var optionalFields: [MissingInfoField] {
    missingInfoFields.filter { field in
      guard !field.isRequired else { return false }
      switch field.editor {
      case .profile, .metricLink: return !detailsAskedAbove.contains(field.id)
      case .text, .boolean, .film, .eventsLink: return true
      }
    }
  }

  /// What the profile could add, by the page it's edited on.
  var profileGaps: [(page: ProfilePage, titles: [String])] {
    let fields = optionalFields
    return ProfilePage.allCases.compactMap { page in
      let titles = fields.filter { $0.editor == .profile(page) }.map(\.title)
      return titles.isEmpty ? nil : (page, titles)
    }
  }

  static func loggedMessage(_ channel: SendChannel, coachName: String) -> String {
    switch channel {
    case .email: return String(localized: "Logged email to Coach \(coachName).")
    case .text: return String(localized: "Logged text to Coach \(coachName).")
    case .dm: return String(localized: "Logged Instagram DM to Coach \(coachName).")
    }
  }
}

extension QuickCommunicationViewModel.SendChannel {
  var interactionType: InteractionType {
    switch self {
    case .email: return .email
    case .text: return .text
    case .dm: return .directMessage
    }
  }
}

extension QuickCommunicationViewModel.MissingInfoField {
  /// Generic on purpose and flagged until edited; the send-time reuse check still blocks it
  /// going to a second program. Mirrors web `PROGRAM_NOTE_STARTER` (utils/communication/missingInfo.ts).
  static let programNoteStarter =
    "I've been following your program and I'm very interested in learning more about the opportunity to compete there."
  static var rosterNeedHelp: String {
    String(localized: """
      Check the roster. Is anyone at your position graduating? Only mention what you've verified.
      """)
  }
  static let personalizeFlag = String(localized: "Personalize this for each school")
}
