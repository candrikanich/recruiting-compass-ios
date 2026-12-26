import Foundation
import Supabase

/// An access token with the account it belongs to, read from the session at the same moment.
struct AccountToken: Sendable {
  let userId: String
  let accessToken: String

  static func current(in manager: SupabaseManager) async throws -> AccountToken {
    let session = try await manager.client.auth.session
    return AccountToken(userId: session.user.id.uuidString.lowercased(), accessToken: session.accessToken)
  }
}
