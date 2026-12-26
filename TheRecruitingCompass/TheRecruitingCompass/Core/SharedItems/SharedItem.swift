import Foundation

/// Something shared to the app from another app, waiting for its owner to review it. It is not a record yet: nothing
/// is created until the review form is saved.
struct SharedItem: Codable, Identifiable, Equatable, Sendable {
  enum Kind: String, Codable, Sendable {
    case event, video, document
  }

  let id: UUID
  let ownerId: String
  let createdAt: Date
  let kind: Kind
  let title: String
  let url: URL?
  let fileName: String?
}

extension SharedItem.Kind {
  var label: String {
    switch self {
    case .event: return String(localized: "Event")
    case .video: return String(localized: "Video link")
    case .document: return String(localized: "Document")
    }
  }

  var icon: String {
    switch self {
    case .event: return "calendar"
    case .video: return "play.rectangle"
    case .document: return "doc"
    }
  }
}
