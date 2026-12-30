import Foundation

/// First-run copy and rules, kept out of the views so tests can pin the wording. The strings match web
/// (`utils/firstRun.ts`, web#1536) word for word.
enum FirstRunCopy {
  static let intro =
    "The Recruiting Compass guides your family through recruiting: what to do next, with every school, "
    + "coach, and conversation in one place."

  static let playerSchoolPrompt = "Which school are you most excited about?"
  static let parentSchoolPrompt = "Which school is your athlete most excited about?"
  static let skipLabel = "Not sure yet"

  static func schoolPrompt(for role: UserRole?) -> String {
    role == .parent ? parentSchoolPrompt : playerSchoolPrompt
  }

  static func addedConfirmation(schoolName: String) -> String {
    "Added \(schoolName) to your favorites."
  }

  static let helpFirstSchool =
    "The last step of setup asks which school you're most excited about. Search for it and pick it, and it's "
    + "added to your list as a favorite. Parents are asked which school their athlete is most excited about, "
    + "even before the athlete has joined: the school waits on the family's list for them. "
    + "Everyone gets this step, whatever their age. Not sure yet? Tap Not sure yet. Nothing is marked "
    + "incomplete, and you can add schools any time from the Schools tab."

  static let helpDashboard =
    "Next up, at the top of Home, is the one list of what to do. The most important step has the big "
    + "button. It brings together your setup steps, reminders about schools and coaches, and the tasks for your "
    + "grade. Tap Show more to see the rest, or Hide setup steps if you only want reminders and tasks."

  static let helpAwaySummary =
    "Back after 3 or more days? Since you were away shows above Next up with new forwarded emails, interactions your "
    + "family logged, and what's coming up in the next 14 days. It goes away after a day, or when you dismiss it."

  static let helpPaceMeaning =
    "Pace comes from three things: how your finished tasks for this year compare with how far into the school "
    + "year you are, how recently you've talked with coaches, and how many of your schools you've contacted. The "
    + "school year runs July 1 to June 30, so no task is behind on July 1. Pace shows up once you've added a "
    + "coach and logged a conversation, always with one thing you can do about it."

  static let helpPace =
    "Your pace appears once you've added a coach and logged a conversation. Until then there's "
    + "nothing to measure, so we don't show one."

  static let nextStepsUnavailable = "Couldn't load your next steps. Pull to refresh."

  /// The athlete already in the family, if any. A parent gets the school step either way (the school belongs
  /// to the family, so it is the athlete's once they join); this only decides whose recommendations to load.
  static func connectedAthlete(in members: [FamilyMember]) -> FamilyMember? {
    members.first(where: \.isAthlete)
  }

  // MARK: - Parent before the athlete joins (web#1540)

  static func pendingStepsHeading(athleteFirstName: String?, grade: Int?) -> String {
    let year = grade.flatMap { [9: "freshman", 10: "sophomore", 11: "junior", 12: "senior"][$0] }.map { "\($0) year " }
    return "\(athleteFirstName ?? "Your athlete")'s \(year ?? "")steps"
  }

  static func pendingStepsNote(athleteFirstName: String?) -> String {
    "\(athleteFirstName ?? "Your athlete") completes these after joining."
  }

  static let pendingTopSchoolLabel = "Top school so far: "

  static let helpFirstCoach =
    "Don't know a coach yet? The coach step on Home names your favorite school, or your only one, and opens the "
    + "form with it selected. Most programs list coaches on their athletics site, and the form links to it when we "
    + "have the address."

  static let helpParentBeforeAthlete =
    "If you sign up before your athlete does, you can start right away. Home shows what to do next: add a "
    + "school, invite your athlete, add a coach you know, or add a camp or showcase. Everything you add is saved, and "
    + "they see it all when they join. Below that are the steps for their grade. You can read them but not complete "
    + "them, because your athlete does that themselves. Anything they entered during their own signup is kept over "
    + "what you entered."

  static let helpViewingAthlete =
    "Once your athlete joins, Home and Timeline say whose recruiting you're viewing. Changes you make are "
    + "shared with the whole family. If you follow more than one athlete, tap Switch beside that line to change "
    + "athletes."

  /// The pending-athlete card replaces the timeline card for a parent whose family has no athlete yet: that card
  /// reads the signed-in user's own timeline, which for a parent is not the athlete's. Waits for the family read
  /// so a parent whose athlete simply has not loaded yet never flashes it.
  static func showsPendingAthleteCard(isParent: Bool, membership: FamilyMembershipStatus, athleteCount: Int) -> Bool {
    isParent && membership == .member && athleteCount == 0
  }
}
