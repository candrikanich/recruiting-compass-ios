/// A form Home opens over itself, whichever card asked for it.
enum HomeFormSheet: Identifiable, Equatable {
  case coach(schoolId: String?)
  case event

  var id: String {
    switch self {
    case .coach: "coach"
    case .event: "event"
    }
  }

  /// `nil` when the destination isn't one of these forms.
  init?(_ destination: NextUpDestination) {
    guard case .addCoach(let schoolId) = destination else { return nil }
    self = .coach(schoolId: schoolId)
  }

  init?(_ step: ParentDayOne.Step, coachSchool: FirstCoachSchool?) {
    switch step {
    case .coach: self = .coach(schoolId: coachSchool?.id)
    case .event: self = .event
    case .school, .anotherSchool, .invite: return nil
    }
  }
}
