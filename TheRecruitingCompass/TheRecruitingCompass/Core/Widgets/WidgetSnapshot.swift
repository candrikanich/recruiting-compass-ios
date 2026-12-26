import Foundation

/// What the Home Screen widgets draw, and nothing more. The app writes it and the widget extension only reads it.
/// It must never hold the session, tokens, email addresses or phone numbers.
enum WidgetSnapshot: Codable, Equatable {
  case signedOut
  case nextUp(NextUp)

  struct NextUp: Codable, Equatable {
    /// nil when there is nothing left to do.
    let step: Step?
    /// The title of the step after this one.
    let then: String?
    let viewer: Viewer
    let updatedAt: Date
  }

  struct Step: Codable, Equatable {
    let title: String
    let schoolName: String?
    let why: String?
    let action: String
    let link: URL
  }

  enum Viewer: Codable, Equatable {
    case player
    case parent(athleteFirstName: String?)
  }
}
