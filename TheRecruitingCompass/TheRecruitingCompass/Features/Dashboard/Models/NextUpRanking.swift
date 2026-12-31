import Foundation

/// One unfinished setup step, worded for the viewer.
struct NextUpSetupStep: Equatable, Sendable {
  let key: NuxChecklistKey
  let label: String
  let why: String
  let action: String
  let destination: NextUpDestination

  /// Every step in checklist order. A parent's wording names the athlete, never the parent.
  /// - Parameter coachSchool: named in the coach step, when there is one to name.
  static func all(
    isParent: Bool, athleteName: String, coachSchool: FirstCoachSchool? = nil
  ) -> [NextUpSetupStep] {
    NuxChecklistKey.allCases.map { key in
      let copy = copy(for: key, athleteName: athleteName)
      let school = key == .firstCoach ? coachSchool : nil
      return NextUpSetupStep(
        key: key,
        label: school?.stepTitle ?? (isParent ? copy.parent : copy.player),
        why: copy.why,
        action: copy.action,
        destination: school.map { .addCoach(schoolId: $0.id) } ?? NextUpDestination(key))
    }
  }

  private struct Copy {
    let player: String
    let parent: String
    let why: String
    let action: String
  }

  private static func copy(for key: NuxChecklistKey, athleteName name: String) -> Copy {
    switch key {
    case .sport:
      return Copy(
        player: String(localized: "Choose your sport"), parent: String(localized: "Set \(name)'s sport"),
        why: String(localized: "Unlocks recommendations, timeline, and recruiting calendar"),
        action: String(localized: "Choose sport"))
    case .firstSchool:
      return Copy(
        player: String(localized: "Add your first school"), parent: String(localized: "Add a school to track"),
        why: String(localized: "See how you match with real programs"),
        action: String(localized: "Add school"))
    case .academics:
      return Copy(
        player: String(localized: "Complete your academics"), parent: String(localized: "Add \(name)'s academics"),
        why: String(localized: "Test scores power academic fit; GPA tailors school suggestions"),
        action: String(localized: "Add academics"))
    case .firstCoach:
      return Copy(
        player: String(localized: "Add your first coach"), parent: String(localized: "Help \(name) track a coach"),
        why: String(localized: "Start building relationships with college coaches"),
        action: String(localized: "Add coach"))
    case .inviteFamily:
      return Copy(
        player: String(localized: "Invite your family"), parent: String(localized: "Invite \(name) to take over"),
        why: String(localized: "Work together on the recruiting journey"),
        action: String(localized: "Invite"))
    case .profile80:
      return Copy(
        player: String(localized: "Complete your profile (80%+)"),
        parent: String(localized: "Complete \(name)'s profile (80%+)"),
        why: String(localized: "Full profiles get better recommendations and templates"),
        action: String(localized: "Open profile"))
    case .previewTemplate:
      return Copy(
        player: String(localized: "Preview a coach outreach email"),
        parent: String(localized: "Preview a coach email"),
        why: String(localized: "See how your data auto-fills real outreach templates"),
        action: String(localized: "Open coaches"))
    case .checkTimeline:
      return Copy(
        player: String(localized: "Check your recruiting timeline"),
        parent: String(localized: "Review recruiting timeline"),
        why: String(localized: "Know what to do and when for your sport and grade"),
        action: String(localized: "Open timeline"))
    }
  }
}

/// One row of the dashboard's "Next up" list.
struct NextUpItem: Identifiable {
  enum Source {
    case suggestion(Suggestion)
    case setup(NuxChecklistKey)
    case task(WhatMattersItem)
    case readiness(ReadinessItem.Key)
  }

  let source: Source
  let title: String
  let why: String?
  let action: String
  let destination: NextUpDestination

  var id: String {
    switch source {
    case .suggestion(let suggestion): return "suggestion:\(suggestion.id)"
    case .setup(let key): return "setup:\(key.rawValue)"
    case .task(let task): return "task:\(task.taskId)"
    case .readiness(let key): return "readiness:\(key.rawValue)"
    }
  }

  var suggestion: Suggestion? {
    if case .suggestion(let suggestion) = source { return suggestion }
    return nil
  }

  init(_ suggestion: Suggestion) {
    source = .suggestion(suggestion)
    title = suggestion.message
    why = nil
    action = Self.label(for: suggestion)
    destination = NextUpDestination(suggestion)
  }

  private static func label(for suggestion: Suggestion) -> String {
    switch NextUpDestination(suggestion) {
    case .addSchool: return String(localized: "Add school")
    case .timeline: return String(localized: "Open timeline")
    case .events: return String(localized: "Open events")
    case .videoLinks where suggestion.actionType == "update_video": return String(localized: "Update video")
    case .videoLinks: return String(localized: "Add video")
    case .logInteraction, .addCoach, .coaches, .settings, .metrics, .task: return String(localized: "Log interaction")
    }
  }

  init(_ step: NextUpSetupStep) {
    source = .setup(step.key)
    title = step.label
    why = step.why
    action = step.action
    destination = step.destination
  }

  init(_ task: WhatMattersItem) {
    source = .task(task)
    title = task.title
    why = task.whyItMatters
    action = String(localized: "Open task")
    destination = .task(id: task.taskId)
  }

  init(_ readiness: ReadinessItem) {
    source = .readiness(readiness.key)
    let name = readiness.title.prefix(1).lowercased() + readiness.title.dropFirst()
    title = String(localized: "Before you write to a coach: \(name)")
    why = readiness.detail
    action = String(localized: "Add it")
    destination = NextUpDestination(readiness.key)
  }
}

/// Where an item's button leads.
enum NextUpDestination: Hashable {
  case addSchool
  /// The add-coach form, on this school when there is one.
  case addCoach(schoolId: String?)
  case coaches
  case settings
  case timeline
  /// Timeline, opened on one task.
  case task(id: String)
  case events
  case logInteraction
  case videoLinks
  case metrics

  init(_ key: ReadinessItem.Key) {
    switch key {
    case .metric: self = .metrics
    case .video: self = .videoLinks
    case .basics, .academics: self = .settings
    case .programNote: self = .coaches
    }
  }

  init(_ suggestion: Suggestion) {
    // The rule engine files these under "log_interaction", but logging a conversation isn't how either gets done.
    switch suggestion.ruleType {
    case "ncaa-registration": self = .timeline
    case "showcase-attendance": self = .events
    default:
      switch suggestion.actionType {
      case "add_school": self = .addSchool
      case "add_video", "update_video": self = .videoLinks
      default: self = .logInteraction
      }
    }
  }

  init(_ key: NuxChecklistKey) {
    switch key {
    case .firstSchool: self = .addSchool
    case .firstCoach: self = .addCoach(schoolId: nil)
    case .previewTemplate: self = .coaches
    case .checkTimeline: self = .timeline
    case .sport, .academics, .inviteFamily, .profile80: self = .settings
    }
  }
}

/// Ranks the "Next up" list. The web dashboard ranks with the same rules (`domain/dashboard/nextUp.ts`), and both
/// run the cases in `next-up-cases.json`, so change the rules on both or neither.
enum NextUpRanking {
  static let maxTasks = 3
  /// Nothing else in the app works without these, so they outrank the grade's tasks.
  static let coreSetup: Set<NuxChecklistKey> = [.firstSchool, .firstCoach]

  /// Most important first: urgent action items, first school and coach, medium action items, the grade's next
  /// tasks, low action items, what is worth having before writing to a coach, the rest of setup. Each input keeps
  /// its own order within its tier.
  /// - Parameters:
  ///   - setup: unfinished steps only; empty when the user hid setup.
  ///   - readiness: open items only. Held back until there is a coach to write to.
  static func rank(
    suggestions: [Suggestion], setup: [NextUpSetupStep], tasks: [WhatMattersItem], readiness: [ReadinessItem] = []
  ) -> [NextUpItem] {
    let core = setup.filter { coreSetup.contains($0.key) }
    let rest = setup.filter { !coreSetup.contains($0.key) }
    let hasVideoReminder = suggestions.contains { ["add_video", "update_video"].contains($0.actionType) }
    let ready = core.isEmpty ? readiness.filter { $0.key != .video || !hasVideoReminder } : []
    let tiers: [[NextUpItem]] = [
      suggestions.filter { $0.urgency == .high }.map(NextUpItem.init),
      core.map(NextUpItem.init),
      suggestions.filter { $0.urgency == .medium }.map(NextUpItem.init),
      tasks.prefix(maxTasks).map(NextUpItem.init),
      suggestions.filter { $0.urgency == .low || $0.urgency == .unknown }.map(NextUpItem.init),
      ready.map(NextUpItem.init),
      rest.map(NextUpItem.init)
    ]

    // "You have 0 schools, aim for 20-30" is a poor first thing to read. While the first-school step is open it
    // speaks for that reminder, at the better rank.
    let firstSchool = setup.first { $0.key == .firstSchool }.map(NextUpItem.init)
    var seen = Set<String>()
    return tiers.joined()
      .map { item in purpose(of: item) == addSchoolPurpose ? firstSchool ?? item : item }
      .filter { seen.insert(purpose(of: $0)).inserted }
  }

  private static let addSchoolPurpose = "add_school"

  /// What the item is for. Two items with one purpose would send the user to the same place twice, so only the
  /// higher-ranked place is kept.
  private static func purpose(of item: NextUpItem) -> String {
    switch item.source {
    case .suggestion(let suggestion) where suggestion.actionType == "add_school": return addSchoolPurpose
    case .setup(.firstSchool): return addSchoolPurpose
    case .setup(.sport), .setup(.profile80): return "profile"
    default: return item.id
    }
  }
}
