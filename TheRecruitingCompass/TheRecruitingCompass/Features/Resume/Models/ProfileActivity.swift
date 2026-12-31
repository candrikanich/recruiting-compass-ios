import Foundation

/// A club, job or volunteering the athlete added for their resume. Never on the public profile.
struct ProfileActivity: Codable, Equatable, Sendable {
  enum Kind: String, Codable, CaseIterable, Sendable {
    case extracurricular, service

    var label: String {
      switch self {
      case .extracurricular: return String(localized: "Activity")
      case .service: return String(localized: "Community service")
      }
    }
  }

  var kind: Kind
  var title: String
  var detail: String

  /// Limits the server also enforces. Mirrors web `utils/profile/activities.ts`.
  static let maxCount = 20
  static let maxTextLength = 120

  static func cleaned(_ activities: [ProfileActivity]) -> [ProfileActivity] {
    activities.map {
      ProfileActivity(
        kind: $0.kind, title: $0.title.trimmingCharacters(in: .whitespacesAndNewlines),
        detail: $0.detail.trimmingCharacters(in: .whitespacesAndNewlines))
    }.filter { !$0.title.isEmpty }
  }

  /// The server counts UTF-16 units, so an emoji is more than one.
  static func limited(_ text: String) -> String {
    var text = text
    while text.utf16.count > maxTextLength { text.removeLast() }
    return text
  }
}
