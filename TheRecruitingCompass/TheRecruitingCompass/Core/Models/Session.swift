import Foundation

/// A Supabase auth session containing JWT tokens and the associated user.
///
/// Persisted to Keychain so the session can be restored on next launch without re-authentication.
struct Session: Codable, Sendable {
  /// JWT used to authenticate Supabase RPC and web API requests.
  let accessToken: String
  /// Token scheme; always `"bearer"`.
  let tokenType: String
  /// Number of seconds until `accessToken` expires.
  let expiresIn: Int
  /// Unix timestamp (seconds since epoch) when `accessToken` expires.
  let expiresAt: Int
  /// Opaque token used to obtain a fresh `accessToken` without re-authentication.
  let refreshToken: String
  /// The user whose identity this session represents.
  let user: User

  enum CodingKeys: String, CodingKey {
    case accessToken = "access_token"
    case tokenType = "token_type"
    case expiresIn = "expires_in"
    case expiresAt = "expires_at"
    case refreshToken = "refresh_token"
    case user
  }
}

extension Session {
  /// A profile fetch that fell back to metadata carries no `analyticsOptOut`. Same account only: borrow
  /// what the cached session last knew, so the Keychain copy and the Settings switch keep an opt-out.
  func keepingAnalyticsSetting(from cached: Session?) -> Session {
    guard user.analyticsOptOut == nil, let cached, cached.user.id == user.id else { return self }
    return with(user: user.withAnalyticsOptOut(cached.user.analyticsOptOut))
  }

  func with(user: User) -> Session {
    Session(
      accessToken: accessToken, tokenType: tokenType, expiresIn: expiresIn, expiresAt: expiresAt,
      refreshToken: refreshToken, user: user
    )
  }
}
