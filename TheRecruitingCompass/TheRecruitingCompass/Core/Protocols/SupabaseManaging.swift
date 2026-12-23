import Foundation
import Helpers

/// Protocol for Supabase auth operations. Enables dependency injection and testing (e.g. MockSupabaseManager).
protocol SupabaseManaging: Sendable {
  /// Restores the Supabase client session from stored tokens. Call before getCurrentSession when restoring from Keychain.
  /// Returns the refresh token the client now holds.
  @discardableResult
  func setSession(accessToken: String, refreshToken: String) async throws -> String
  /// Undoes a `setSession` that a newer account change overtook. Does nothing unless the client still holds
  /// `stale`; then it takes `current`'s tokens, or else drops the session on this device.
  func replaceSession(holding stale: String, with current: Session?) async
  /// Authenticates with email and password and returns the resolved user and session.
  func signIn(email: String, password: String, captchaToken: String) async throws -> (user: User, session: Session)
  /// Creates a new Supabase user. The session may be `nil` if email confirmation is required before sign-in.
  func signUp(
    email: String,
    password: String,
    fullName: String,
    role: UserRole,
    familyCode: String?,
    dateOfBirth: String?,
    graduationYear: Int?,
    primarySport: String?,
    gender: String?,
    zipCode: String?,
    captchaToken: String,
    skipVerificationEmail: Bool,
    marketingEmailOptIn: Bool?
  ) async throws -> (user: User, session: Session?)
  /// Establishes a session from a service-role magiclink token hash (minted by
  /// signup-minor.post.ts), consumed via `verifyOTP`. No password/captcha
  /// needed — the token itself is the authorization.
  func signInWithTokenHash(_ tokenHash: String) async throws -> (user: User, session: Session)
  /// Invalidates the current session on the Supabase backend.
  func signOut() async throws
  /// Returns the active session — refreshing the access token if it has expired — with the user's profile
  /// freshly read from `users`, or `nil` when there is no session. Each call costs that profile read.
  func getCurrentSession() async throws -> Session?
  /// Sends a new verification email to the given address.
  func resendVerificationEmail(email: String, captchaToken: String) async throws
  /// Sends a password-reset email to the given address.
  func resetPasswordForEmail(email: String, captchaToken: String) async throws
  /// Updates the password for the currently authenticated Supabase user.
  func updatePassword(newPassword: String) async throws
  /// Returns the current Supabase auth user's `user_metadata`, or `nil` if there's no active session.
  func currentUserMetadata() async -> [String: AnyJSON]?
}
