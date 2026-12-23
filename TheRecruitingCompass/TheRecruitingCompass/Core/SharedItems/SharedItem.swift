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
