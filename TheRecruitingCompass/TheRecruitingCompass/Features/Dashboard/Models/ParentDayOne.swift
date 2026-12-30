import Foundation

/// What a parent can do before their athlete joins (web#2366, #892).
///
/// Web uses the same rules and words (`domain/dashboard/parentDayOne.ts`). Both run the cases in
/// `parent-day-one-cases.json`, so change both or neither.
enum ParentDayOne {
  enum Step: String, CaseIterable, Identifiable {
    case school, invite, coach, event
    case anotherSchool = "another_school"
    var id: String { rawValue }
  }

  struct Item: Equatable {
    let title: String
    let why: String
    let action: String
  }

  /// A coach needs a school, so that step waits for one.
  static func steps(schools: Int, coaches: Int, events: Int, invited: Bool) -> [Step] {
    var steps: [Step] = []
    if schools == 0 { steps.append(.school) }
    if !invited { steps.append(.invite) }
    if schools > 0, coaches == 0 { steps.append(.coach) }
    if events == 0 { steps.append(.event) }
    return steps.isEmpty ? [.anotherSchool] : steps
  }

  static func item(_ step: Step, athleteFirstName: String?, coachSchool: FirstCoachSchool? = nil) -> Item {
    let name = athleteFirstName ?? ParentRestriction.fallbackAthleteName
    return switch step {
    case .school:
      Item(
        title: String(localized: "Add your first school"),
        why: String(localized: "Pick one \(name) is excited about. You can change it any time."),
        action: String(localized: "Add school"))
    case .invite:
      Item(
        title: String(localized: "Invite \(name)"),
        why: String(localized: "They get an email with a link to join your family."),
        action: String(localized: "Invite"))
    case .coach:
      Item(
        title: coachSchool?.stepTitle ?? String(localized: "Add a coach you know"),
        why: coachSchool == nil
          ? String(localized: "Anyone you've met or heard from at a school on your list.")
          : String(localized: "Don't know one yet? The form shows where to look."),
        action: String(localized: "Add coach"))
    case .event:
      Item(
        title: String(localized: "Add a camp or showcase"),
        why: String(localized: "Keep the dates in one place."),
        action: String(localized: "Add event"))
    case .anotherSchool:
      Item(
        title: String(localized: "Add another school"),
        why: String(localized: "Build the list \(name) will start from."),
        action: String(localized: "Add school"))
    }
  }

  static func title(athleteFirstName: String?) -> String {
    String(localized: "Next up for \(athleteFirstName ?? ParentRestriction.fallbackAthleteName)")
  }

  static func note(athleteFirstName: String?) -> String {
    String(localized: "Start now. \(athleteFirstName ?? "Your athlete") will see it all when they join.")
  }
}
