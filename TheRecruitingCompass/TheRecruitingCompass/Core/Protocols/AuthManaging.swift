import Foundation

/// Contract for authentication state management and operations.
///
/// Conform to this protocol to enable dependency injection and mock-based testing.
/// The concrete implementation is `AuthManager` (a singleton). Views and ViewModels
/// depend on `AuthManaging` rather than `AuthManager` directly.
@MainActor
protocol AuthManaging: AnyObject {
  /// Whether a valid, unexpired session is currently active.
  var isAuthenticated: Bool { get }
  /// `true` while the initial session-restore check is in progress on app launch.
  var isCheckingSession: Bool { get }
  /// The currently authenticated user, or `nil` when signed out.
  var user: User? { get }
  /// The session saved at sign-in or launch, or `nil` when signed out. Its access token expires while the app stays
  /// open; send `currentAccessToken()` with a request instead.
  var session: Session? { get }
  /// Whether Face ID / Touch ID unlock is currently enabled for this device.
  var biometricEnabled: Bool { get }
  /// How a parent who signed up in this session got their family, or nil. Signup creates the family itself, so
  /// the family rule alone can't tell a new parent from an existing one. Cleared on sign-out.
  var parentSignupThisSession: ParentSignupKind? { get }
  /// Set to `true` to show the biometric enrollment prompt after a successful login.
  var pendingBiometricEnrollmentOffer: Bool { get set }

  /// Signs in with email and password. Persists the resulting session to Keychain.
  /// - Parameter beforePublish: runs after a session is created but before `isAuthenticated`
  ///   publishes — same ordering guarantee as `signup`'s `beforePublish`, for a caller (e.g.
  ///   invite acceptance) with its own server-side write the onboarding gate depends on. Throwing
  ///   aborts the login: `isAuthenticated` is never published, matching the caller's own failure.
  func login(email: String, password: String, captchaToken: String, beforePublish: (() async throws -> Void)?) async throws
  /// Creates a new account and signs in. Passes `familyCode` to join an existing family unit.
  /// - Parameter dateOfBirth: ISO 8601 date string used for COPPA age-gate enforcement.
  /// - Parameters graduationYear/primarySport/gender/zipCode: player-only onboarding-step-1 draft,
  ///   carried as `pending_*` auth metadata and flushed by `AccountProvisioning` on first session.
  /// - Parameter beforePublish: runs after a session is created but before `isAuthenticated`
  ///   publishes — same ordering guarantee as the `pending_*` flush, for a caller (e.g. invite
  ///   acceptance) with its own server-side write the onboarding gate depends on. Throwing aborts
  ///   the signup: `isAuthenticated` is never published, matching the caller's own failure.
  /// - Parameter skipVerificationEmail: pass `true` for invite/guardian-claim signups, whose
  ///   acceptance handler stamps `email_verified_at` moments later — mirrors web's join.vue/
  ///   guardian-claim callers (see server/api/auth/signup.post.ts).
  /// - Parameter marketingEmailOptIn: marketing consent (web #1066); pass a value only for
  ///   marketing-eligible adults (`MarketingEligibility`), `nil` otherwise so the field is omitted.
  func signup(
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
    marketingEmailOptIn: Bool?,
    beforePublish: (() async throws -> Void)?
  ) async throws
  /// Establishes a session from a service-role magiclink token hash (minted
  /// by signup-minor.post.ts) and persists it to Keychain — the minor-signup
  /// equivalent of `signup`'s session-establishment step, since a minor
  /// signup never returns a password-flow session of its own.
  func establishSession(fromTokenHash tokenHash: String) async throws
  /// Signs out, revokes the Supabase session, and clears Keychain tokens.
  func logout() async throws
  /// Refreshes the access token using the stored refresh token and returns the updated user.
  func refreshSession() async throws -> User
  /// The access token to send with a request, renewed if it has expired. `nil` when signed out, or when the account
  /// changed while it was being renewed.
  func currentAccessToken() async -> String?
  /// Re-sends the email verification link to the given address.
  func resendVerificationEmail(email: String, captchaToken: String) async throws
  /// Triggers a Supabase password-reset email to the given address.
  func resetPasswordForEmail(email: String, captchaToken: String) async throws
  /// Updates the password for the currently authenticated user.
  func updatePassword(newPassword: String) async throws
  /// Replaces the locally cached user object without a network call.
  func updateUser(_ user: User)
  /// Enables biometric unlock by storing a flag in Keychain. Throws `BiometricError` if not available.
  func enableBiometrics() throws
  /// Removes the biometric-enabled flag from Keychain.
  func disableBiometrics()
  /// Presents the Face ID / Touch ID prompt and throws `BiometricError` on failure or cancellation.
  func authenticateWithBiometrics() async throws
}

extension AuthManaging {
  var parentSignupThisSession: ParentSignupKind? { nil }
}

/// `ordinary`: a plain signup, which web sends to the parent wizard. `invited`: an invite signup, which joins an
/// existing family and (on web) goes to /onboarding only if the accept left onboarding incomplete.
enum ParentSignupKind: Equatable {
  case ordinary
  case invited
}
