import Foundation

/// The two web routes the Inbox may call: list the family's leads, and resolve or dismiss one.
protocol ProfileInboxServicing: Sendable {
  func fetchInbox(familyUnitId: String) async throws -> ProfileInbox
  func dismiss(leadId: String, familyUnitId: String) async throws
  func resolve(leadId: String, interactionId: String, familyUnitId: String) async throws
}

/// A failure the Inbox can describe; `message` is the server's own text and is set only where it is safe to show.
struct ProfileInboxError: Error, Equatable {
  var message: String?
}
