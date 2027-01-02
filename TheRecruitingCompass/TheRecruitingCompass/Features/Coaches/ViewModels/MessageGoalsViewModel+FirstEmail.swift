import Foundation

/// What a first email to a coach is shown with.
extension MessageGoalsViewModel {
  /// An email to a coach never contacted before, however it was started.
  var isFirstEmail: Bool {
    guard composer.channel == .email else { return false }
    switch start {
    case .goal(.intro), .goal(.areaCoach): return true
    case .event: return !CoachContact.hasReachedOut(contacts ?? [], today: today())
    case .own, .saved: return contacts?.isEmpty == true
    case .goal, nil: return false
    }
  }

  /// The tip only drives a suggestion; it never holds the send.
  var showsOpeningTip: Bool {
    isFirstEmail && !isTipDismissed && AreaCoachRules.opensWithAthlete(composer.cleanBody)
  }

  /// What silence after a first email can mean, with the contact date when a checked rule has one.
  var replyNote: String {
    let context = composer.resolvedContext
    return PeriodCardContent.noReplyNote(
      rules: composer.contactWindowRules,
      division: context?.tables["schools"]?["division"].flatMap(Division.init(rawValue:)),
      athlete: PeriodAthlete(
        sport: context?.derived["sport"], gender: context?.prefs["gender"],
        graduationYear: context?.tables["users"]?["graduation_year"].flatMap(Int.init)),
      now: now())
  }
}
