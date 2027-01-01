import Foundation

/// One Parent Playbook tip as the server words it (web `types/api/parentPlaybook.ts`). The app never chooses,
/// rewrites or records which tip it was: an id or its text says something about the athlete.
struct ParentTip: Decodable, Equatable, Identifiable, Sendable {
  struct Link: Decodable, Equatable, Sendable {
    let label: String
    let to: String
  }

  let id: String
  let body: String
  let link: Link?

  /// Nil for no link, and for a path this version has no screen for.
  var destination: ParentTipDestination? {
    link.flatMap { ParentTipDestination(rawValue: $0.to) }
  }
}

/// The web paths a tip can point at.
enum ParentTipDestination: String, CaseIterable, Sendable {
  case schools = "/schools"
  case calendar = "/calendar"
  case messageTemplates = "/settings/communication-templates"

  var route: SidebarRoute {
    switch self {
    case .schools: SidebarRoute(destination: .schools)
    case .calendar: SidebarRoute(destination: .calendar)
    case .messageTemplates: SidebarRoute(destination: .settings, morePath: [.communicationTemplates])
    }
  }
}

/// Who gets the Playbook. The server refuses anyone else; this keeps the way in off their screens.
enum ParentPlaybookAccess {
  /// The family row decides once it is loaded; the account's role covers the moment before.
  static func isParent(member: FamilyMember?, role: UserRole?) -> Bool {
    member?.isParent ?? (role == .parent)
  }

  /// The athlete a parent has on screen. Nil for anyone who isn't a parent, and until an athlete is selected.
  static func athleteId(member: FamilyMember?, selectedAthlete: FamilyMember?) -> String? {
    guard member?.isParent == true, let selectedAthlete, selectedAthlete.isAthlete else { return nil }
    return selectedAthlete.userId
  }
}
