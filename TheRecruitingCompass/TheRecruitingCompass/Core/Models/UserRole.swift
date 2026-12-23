import Foundation

enum UserRole: String, Codable, CaseIterable, Sendable {
  case parent
  case player

  var displayName: String {
    switch self {
    case .parent:
      return String(localized: "Parent")
    case .player:
      return String(localized: "Athlete")
    }
  }

  var icon: String {
    switch self {
    case .parent:
      return "person.crop.circle"
    case .player:
      return "sportscourt"
    }
  }

  /// Signup wording, the same as web's `utils/signupRoles.ts`; change both together.
  var signupTitle: String {
    switch self {
    case .parent:
      return String(localized: "I'm a parent")
    case .player:
      return String(localized: "I'm the athlete")
    }
  }

  var description: String {
    switch self {
    case .parent:
      return String(localized: "You set things up, then invite your athlete.")
    case .player:
      return String(localized: "You run your own list, and a parent can join you.")
    }
  }

  /// One label rather than a hint, because people can turn VoiceOver hints off.
  var signupAccessibilityLabel: String {
    "\(signupTitle). \(description)"
  }

  /// Both roles create their own family at signup; neither requires a family code at signup.
  /// Parents join additional families via code in Family management; players invite parents via email.
  var requiresFamilyCode: Bool {
    false
  }
}
