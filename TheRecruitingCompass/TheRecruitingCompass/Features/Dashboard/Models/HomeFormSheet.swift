/// A form Home opens over itself, whichever card asked for it.
enum HomeFormSheet: Identifiable {
  case coach(schoolId: String?)
  case event

  var id: String {
    switch self {
    case .coach: "coach"
    case .event: "event"
    }
  }
}
