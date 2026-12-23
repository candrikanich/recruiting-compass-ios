import Foundation
import OSLog
import SwiftUI
import Observation

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "AuthManager")

@Observable
@MainActor
final class AuthManager: AuthManaging {
  nonisolated deinit {}
  static let shared = AuthManager()

  var isAuthenticated = false
  var isCheckingSession = true
  /// A session restored at launch waits for Face ID. Signing in with a password never locks.
  private(set) var isLocked = false
  var user: User?
  var session: Session?
  var pendingBiometricEnrollmentOffer: Bool = false
  private(set) var parentSignupThisSession: ParentSignupKind?

  /// Changes whenever the signed-in account does, so a request still in flight can tell its answer is late.
  private var accountGeneration = 0
  private var isSigningOut = false

  private let keychain = KeychainHelper.shared
  /// Saves a new signup's session to the Keychain; a seam so a test can make it fail.
  private let persistSession: (Session) throws -> Void
  private static let sessionKeyName = "savedSession"
  private let sessionKey = AuthManager.sessionKeyName
  private let supabaseManager: any SupabaseManaging
  private let biometricEnabledKey = "biometricEnabled"
  private let biometricService: any BiometricServiceProtocol
  private let accountProvisioning: any AccountProvisioning
  private let widgetSnapshots: WidgetSnapshotStore

  var biometricEnabled: Bool {
    (try? keychain.load(Bool.self, forKey: biometricEnabledKey)) ?? false
  }

  init(
    supabaseManager: (any SupabaseManaging)? = nil,
    biometricService: (any BiometricServiceProtocol)? = nil,
    accountProvisioning: (any AccountProvisioning)? = nil,
    persistSession: ((Session) throws -> Void)? = nil,
    widgetSnapshots: WidgetSnapshotStore = .shared
  ) {
    self.widgetSnapshots = widgetSnapshots
    self.persistSession = persistSession ?? { try KeychainHelper.shared.save($0, forKey: AuthManager.sessionKeyName) }
    self.supabaseManager = supabaseManager ?? SupabaseManager.shared
    self.biometricService = biometricService ?? BiometricService()
    self.accountProvisioning = accountProvisioning ?? AccountProvisioningService(
      supabaseManager: self.supabaseManager,
      preferenceService: PreferenceServiceImpl(supabaseManager: .shared)
    )
    #if DEBUG
    if ProcessInfo.processInfo.arguments.contains("--uitesting") {
      // Clear persisted session so UI tests always start from the landing screen.
      // Debug-only: a Release binary must never honor this session-wiping flag.
      try? KeychainHelper.shared.delete(forKey: "savedSession")
      isCheckingSession = false
      return
    }
    #endif
    // Unstructured Task is intentional: @Observable classes cannot have async init.
    // @MainActor ensures session restoration runs on the main thread.
    Task {
      await restoreSession()
    }
  }

  func login(
    email: String,
    password: String,
    captchaToken: String,
    beforePublish: (() async throws -> Void)? = nil
  ) async throws {
    logger.debug("Attempting login for: \(email.prefix(3))***")
    do {
      let (user, session) = try await supabaseManager.signIn(email: email, password: password, captchaToken: captchaToken)
      // Run caller's hook, then flush, BEFORE publishing isAuthenticated: anything reacting to
      // that flag (e.g. OnboardingContainerView deciding its starting step) must only ever see
      // canonical preferences after any pending signup/invite-time metadata has already landed
      // there. Mirrors signup()'s beforePublish ordering — see its comment for the same rationale.
      // A throw here (e.g. invite acceptance failed) aborts login entirely: isAuthenticated must
      // never publish true for a caller whose own prerequisite write didn't happen.
      try await beforePublish?()
      await accountProvisioning.flushPendingOnboardingStep1()
      accountGeneration += 1
      self.user = user
      self.session = session
      self.isAuthenticated = true

      // Save session to Keychain
      try keychain.save(session, forKey: sessionKey)
      Analytics.identify(user: user)
      logger.info("Login successful for user: \(user.id, privacy: .private)")
    } catch {
      self.isAuthenticated = false
      logger.error("Login failed: \(error.localizedDescription)")
      throw error
    }
  }

  func establishSession(fromTokenHash tokenHash: String) async throws {
    logger.debug("Establishing session from magiclink token hash")
    do {
      let (user, session) = try await supabaseManager.signInWithTokenHash(tokenHash)

      // Persist before publishing: verifyOTP already consumed the single-use
      // tokenHash and left the Supabase client's own session live, so a
      // Keychain-save failure here must not present as "signup failed" (the
      // account exists and retrying would hit a duplicate-account response)
      // — it's cleaned up in the catch below and surfaced as
      // accountCreatedButSignInFailed, directing the player to log in.
      try keychain.save(session, forKey: sessionKey)

      // Same ordering guarantee as login()/signup() above.
      await accountProvisioning.flushPendingOnboardingStep1()
      accountGeneration += 1
      self.user = user
      self.session = session
      self.isAuthenticated = true

      Analytics.identify(user: user)
      logger.info("Session established for user: \(user.id, privacy: .private)")
    } catch {
      // The Supabase client may already hold a live session from verifyOTP
      // even though we're not publishing it — sign it out so the client and
      // our own published state (both never set, or already reset here if a
      // later step failed) stay consistent.
      try? await supabaseManager.signOut()
      accountGeneration += 1
      self.user = nil
      self.session = nil
      self.isAuthenticated = false
      let message = AuthError.userMessage(
        for: error, fallback: "Couldn't sign you in with that link. Check your connection and try again."
      )
      logger.error("Session establishment failed: \(error.localizedDescription)")
      throw AuthError.accountCreatedButSignInFailed(message)
    }
  }

  func signup(
    email: String,
    password: String,
    fullName: String,
    role: UserRole,
    familyCode: String?,
    dateOfBirth: String? = nil,
    graduationYear: Int? = nil,
    primarySport: String? = nil,
    gender: String? = nil,
    zipCode: String? = nil,
    captchaToken: String,
    skipVerificationEmail: Bool = false,
    marketingEmailOptIn: Bool? = nil,
    beforePublish: (() async throws -> Void)? = nil
  ) async throws {
    logger.debug("Attempting signup for: \(email.prefix(3))*** role: \(role.rawValue)")
    if let dob = dateOfBirth, COPPAHelper.isUnderAge(dob) {
      logger.info("Signup blocked: COPPA age restriction")
      throw AuthError.coppaUnderAge
    }
    var identifiedDuringSignup = false
    do {
      let (user, session) = try await supabaseManager.signUp(
        email: email,
        password: password,
        fullName: fullName,
        role: role,
        familyCode: familyCode,
        dateOfBirth: dateOfBirth,
        graduationYear: graduationYear,
        primarySport: primarySport,
        gender: gender,
        zipCode: zipCode,
        captchaToken: captchaToken,
        skipVerificationEmail: skipVerificationEmail,
        marketingEmailOptIn: marketingEmailOptIn
      )
      // Identify first so signup_completed lands on the user, not the anonymous ID.
      Analytics.identify(user: user)
      identifiedDuringSignup = true
      OnboardingAnalytics.signupCompleted(role: role)
      if session == nil {
        // Email confirmation pending: nobody is signed in on this device yet, so don't leave the
        // analytics identity on an account that may never be used here.
        Analytics.reset()
        identifiedDuringSignup = false
      }
      // Flush BEFORE publishing isAuthenticated (see login()'s equivalent comment) — a
      // signup that returns a session immediately (no email confirmation required) must
      // not let the onboarding container see this user as authenticated before their
      // own signup-time sport/grad-year metadata has landed in canonical preferences.
      if session != nil {
        try await beforePublish?()
        await accountProvisioning.flushPendingOnboardingStep1()
      }
      // Persist before publishing and before the signal below: a failed save must leave neither a published
      // user nor a first-run signal behind for the next login on this device.
      if let session {
        try persistSession(session)
      }
      // Set before publishing, so the first onboarding evaluation already sees it. Invite signups join an
      // existing family and skip the verification email.
      if session != nil, role == .parent {
        parentSignupThisSession = skipVerificationEmail ? .invited : .ordinary
      } else {
        parentSignupThisSession = nil
      }
      accountGeneration += 1
      self.user = user
      self.session = session
      self.isAuthenticated = session != nil
      logger.info("Signup successful for user: \(user.id, privacy: .private), session: \(session != nil)")
    } catch {
      // The account was created even though the follow-up sign-in failed, so it still counts. The error
      // carries no user ID, so this one event stays anonymous.
      if case AuthError.accountCreatedButSignInFailed = error {
        OnboardingAnalytics.signupCompleted(role: role)
      }
      // A later step failed after identify: don't let the next account on this device log under this one.
      if identifiedDuringSignup { Analytics.reset() }
      self.parentSignupThisSession = nil
      self.isAuthenticated = false
      logger.error("Signup failed: \(error.localizedDescription)")
      throw error
    }
  }

  func refreshSession() async throws -> User {
    logger.debug("Refreshing session")
    let generation = accountGeneration
    do {
      guard let newSession = try await supabaseManager.getCurrentSession() else {
        throw AuthError.serverError("No session after refresh")
      }
      // The answer belongs to whoever was signed in when it was asked for.
      guard generation == accountGeneration else { throw CancellationError() }
      self.session = newSession
      self.user = newSession.user
      try keychain.save(newSession, forKey: sessionKey)
      logger.info("Session refreshed for user: \(newSession.user.id, privacy: .private)")
      return newSession.user
    } catch {
      logger.error("Session refresh failed: \(error.localizedDescription)")
      throw error
    }
  }

  func resendVerificationEmail(email: String, captchaToken: String) async throws {
    logger.debug("Resending verification email to: \(email.prefix(3))***")
    do {
      try await supabaseManager.resendVerificationEmail(email: email, captchaToken: captchaToken)
      logger.info("Verification email sent")
    } catch {
      logger.error("Resend verification failed: \(error.localizedDescription)")
      throw error
    }
  }

  func resetPasswordForEmail(email: String, captchaToken: String) async throws {
    logger.debug("Requesting password reset for: \(email.prefix(3))***")
    do {
      try await supabaseManager.resetPasswordForEmail(email: email, captchaToken: captchaToken)
      logger.info("Password reset email sent")
    } catch {
      logger.error("Password reset request failed: \(error.localizedDescription)")
      throw error
    }
  }

  func updatePassword(newPassword: String) async throws {
    logger.debug("Updating password")
    do {
      try await supabaseManager.updatePassword(newPassword: newPassword)
      logger.info("Password updated successfully")
    } catch {
      logger.error("Password update failed: \(error.localizedDescription)")
      throw error
    }
  }

  /// Ignores an edit for any account but the signed-in one: a save can answer after the account changed.
  func updateUser(_ user: User) {
    guard user.id == self.user?.id else { return }
    self.user = user
    if var session = session {
      session = Session(
        accessToken: session.accessToken,
        tokenType: session.tokenType,
        expiresIn: session.expiresIn,
        expiresAt: session.expiresAt,
        refreshToken: session.refreshToken,
        user: user
      )
      self.session = session
      do {
        try keychain.save(session, forKey: sessionKey)
      } catch {
        // Session stays valid in memory; the next launch will require re-login.
        logger.error("Failed to persist session to Keychain: \(error.localizedDescription)")
      }
    }
  }

  func enableBiometrics() throws {
    try keychain.save(true, forKey: biometricEnabledKey)
  }

  func disableBiometrics() {
    try? keychain.delete(forKey: biometricEnabledKey)
  }

  func authenticateWithBiometrics() async throws {
    try await biometricService.authenticate(reason: "Sign in to The Recruiting Compass")
    isLocked = false
  }

  func logout() async throws {
    accountGeneration += 1
    isSigningOut = true
    defer { isSigningOut = false }
    // Delete device token before clearing user identity
    await PushNotificationManager.shared.deleteDeviceToken()
    do {
      try await supabaseManager.signOut()
    } catch {
      // Ignore sign-out errors and continue with local cleanup
      logger.warning("Sign-out from Supabase failed, local session will be cleared: \(error.localizedDescription)")
    }

    Analytics.reset()
    self.user = nil
    self.parentSignupThisSession = nil
    self.session = nil
    self.isAuthenticated = false
    self.isLocked = false
    widgetSnapshots.save(.signedOut)

    // Clear session from Keychain
    try? keychain.delete(forKey: sessionKey)
    disableBiometrics()
  }

  func restoreSession() async {
    logger.debug("Restoring session from Keychain")
    isCheckingSession = true
    defer { isCheckingSession = false }

    do {
      let savedSession: Session = try keychain.load(Session.self, forKey: sessionKey)
      // Decided before the network call: if the phone locks during it, the Keychain can't be read and
      // the app would open unlocked.
      isLocked = biometricEnabled
      let now = Int(Date.now.timeIntervalSince1970)

      if savedSession.expiresAt > now {
        logger.debug("Cached session valid, refreshing to get latest user data")
        await refreshAndSaveSession(fallback: savedSession)
      } else {
        logger.debug("Cached session expired, attempting refresh")
        await refreshAndSaveSession(fallback: nil)
      }
    } catch {
      logger.info("No saved session found, user must log in")
      clearSession()
    }
  }

  /// Attempts to refresh the Supabase session and persist the result to Keychain.
  /// - Parameter fallback: If provided and refresh fails, uses this cached session instead of clearing state.
  private func refreshAndSaveSession(fallback: Session?) async {
    let savedSession = try? keychain.load(Session.self, forKey: sessionKey)
    let generation = accountGeneration
    let (restoredToken, result) = await readSession(restoring: savedSession)

    // Checked before every outcome: a late failure must not clear a newer account's session either.
    guard await keepsRestore(since: generation, restoredToken: restoredToken) else { return }

    switch result {
    case .success(let newSession):
      if let fetched = newSession {
        let newSession = fetched.keepingAnalyticsSetting(from: savedSession)
        let updatedUser = newSession.user
        // Flush BEFORE publishing isAuthenticated — see login()'s equivalent comment.
        // Covers a restored/refreshed session for a player who signed up, never had
        // pending_* metadata flushed (e.g. app was killed before login()'s own flush
        // ran), and is only now completing that on relaunch.
        await accountProvisioning.flushPendingOnboardingStep1()
        guard await keepsRestore(since: generation, restoredToken: restoredToken) else { return }
        self.session = newSession
        self.user = updatedUser
        self.isAuthenticated = true
        try? keychain.save(newSession, forKey: sessionKey)
        Analytics.identify(user: updatedUser)
        logger.info("Session refreshed and saved for user: \(updatedUser.id, privacy: .private)")
      } else {
        logger.warning("No session returned after refresh, clearing state")
        clearSession()
        try? keychain.delete(forKey: sessionKey)
      }
    case .failure(let error):
      if let authError = error as? AuthError, case .sessionInvalid = authError {
        // Auth user was deleted (e.g. from Supabase); don't use stale fallback
        logger.warning("Session invalid (user may have been deleted), clearing state")
        clearSession()
        try? keychain.delete(forKey: sessionKey)
        return
      }
      if let fallback {
        // Refresh failed but cached session is still valid — use it
        logger.warning("Session refresh failed, using cached session: \(error.localizedDescription)")
        await accountProvisioning.flushPendingOnboardingStep1()
        guard await keepsRestore(since: generation, restoredToken: restoredToken) else { return }
        self.session = fallback
        self.user = fallback.user
        self.isAuthenticated = true
        // Offline launch: the SDK may have lost its persisted opt-out, so re-apply the cached account's choice.
        Analytics.applyConsent(optOut: fallback.user.analyticsOptOut)
      } else {
        logger.error("Session refresh failed, clearing state: \(error.localizedDescription)")
        clearSession()
        try? keychain.delete(forKey: sessionKey)
      }
    }
  }

  /// Hands the client the saved tokens, then reads the session. Returns the refresh token it was handed, if any.
  private func readSession(restoring savedSession: Session?) async -> (String?, Result<Session?, Error>) {
    // Capture Sendable references before hopping off the main actor
    let mgr = supabaseManager
    let log = logger

    // Run all Supabase network calls off the main actor so a slow/timed-out
    // refresh (can take up to ~157s on iOS) doesn't block UI input.
    return await Task.detached { () -> (String?, Result<Session?, Error>) in
      var restoredToken: String?
      if let saved = savedSession {
        do {
          restoredToken = try await mgr.setSession(accessToken: saved.accessToken, refreshToken: saved.refreshToken)
        } catch {
          log.error("Failed to set saved session: \(error.localizedDescription)")
        }
      }
      // Reads the user's profile row along with the session — one fetch covers both.
      do {
        return (restoredToken, .success(try await mgr.getCurrentSession()))
      } catch {
        return (restoredToken, .failure(error))
      }
    }.value
  }

  /// False once the account has changed since `generation`. The restore's write to the Supabase client is
  /// then undone, and the caller keeps nothing else from it.
  private func keepsRestore(since generation: Int, restoredToken: String?) async -> Bool {
    guard generation != accountGeneration else { return true }
    if let restoredToken {
      await supabaseManager.replaceSession(holding: restoredToken, with: isSigningOut ? nil : session)
    }
    return false
  }

  private func clearSession() {
    accountGeneration += 1
    self.session = nil
    self.user = nil
    self.parentSignupThisSession = nil
    self.isAuthenticated = false
    self.isLocked = false
    // A launch with an expired session never had a user, so nothing that watches for sign-out would clear it.
    widgetSnapshots.save(.signedOut)
  }
}
