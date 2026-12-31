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
  private var analyticsSettingOrder = AnalyticsSettingOrder()
  /// The last sign-in or sign-out asked for. The next one starts when it ends.
  private var lastAccountAction: Task<Void, Never>?

  private let keychain = KeychainHelper.shared
  /// Saves a new sign-in's session to the Keychain; a seam so a test can make it fail.
  private let persistSession: (Session) throws -> Void
  private static let sessionKeyName = "savedSession"
  private let sessionKey = AuthManager.sessionKeyName
  private let supabaseManager: any SupabaseManaging
  private let biometricEnabledKey = "biometricEnabled"
  private let biometricService: any BiometricServiceProtocol
  private let accountProvisioning: any AccountProvisioning
  private let widgetSnapshots: WidgetSnapshotStore
  private let signOutPatience: Duration
  /// nil uses the shared manager, resolved at sign-out: it reads `AuthManager.shared` when created.
  private let pushNotifications: (any PushNotificationManaging)?

  var biometricEnabled: Bool {
    (try? keychain.load(Bool.self, forKey: biometricEnabledKey)) ?? false
  }

  init(
    supabaseManager: (any SupabaseManaging)? = nil,
    biometricService: (any BiometricServiceProtocol)? = nil,
    accountProvisioning: (any AccountProvisioning)? = nil,
    persistSession: ((Session) throws -> Void)? = nil,
    signOutPatience: Duration = .seconds(10),
    widgetSnapshots: WidgetSnapshotStore = .shared,
    pushNotifications: (any PushNotificationManaging)? = nil
  ) {
    self.signOutPatience = signOutPatience
    self.widgetSnapshots = widgetSnapshots
    self.pushNotifications = pushNotifications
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
    try await inTurn {
      try await self.performLogin(
        email: email, password: password, captchaToken: captchaToken, beforePublish: beforePublish
      )
    }
  }

  private func performLogin(
    email: String,
    password: String,
    captchaToken: String,
    beforePublish: (() async throws -> Void)?
  ) async throws {
    logger.debug("Attempting login for: \(email.prefix(3))***")
    var published = false
    do {
      let (user, session) = try await supabaseManager.signIn(email: email, password: password, captchaToken: captchaToken)
      // Run caller's hook, then flush, BEFORE publishing isAuthenticated: anything reacting to
      // that flag (e.g. OnboardingContainerView deciding its starting step) must only ever see
      // canonical preferences after any pending signup/invite-time metadata has already landed
      // there. Mirrors signup()'s beforePublish ordering — see its comment for the same rationale.
      // A throw here (e.g. invite acceptance failed) aborts login entirely: isAuthenticated must
      // never publish true for a caller whose own prerequisite write didn't happen.
      try await beforePublish?()
      await accountProvisioning.flushPendingOnboardingStep1(for: user.id)
      accountGeneration += 1
      self.user = user
      self.session = session
      self.isAuthenticated = true
      published = true

      // Save session to Keychain
      try persistSession(session)
      Analytics.identify(user: user)
      logger.info("Login successful for user: \(user.id, privacy: .private)")
    } catch {
      if published {
        self.isAuthenticated = false
      } else {
        await returnClientToShownAccount()
      }
      logger.error("Login failed: \(error.localizedDescription)")
      throw error
    }
  }

  func establishSession(fromTokenHash tokenHash: String) async throws {
    try await inTurn { try await self.performEstablishSession(fromTokenHash: tokenHash) }
  }

  private func performEstablishSession(fromTokenHash tokenHash: String) async throws {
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
      await accountProvisioning.flushPendingOnboardingStep1(for: user.id)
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
      try? keychain.delete(forKey: sessionKey)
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
    try await inTurn {
      try await self.performSignup(
        email: email, password: password, fullName: fullName, role: role, familyCode: familyCode,
        dateOfBirth: dateOfBirth, graduationYear: graduationYear, primarySport: primarySport, gender: gender,
        zipCode: zipCode, captchaToken: captchaToken, skipVerificationEmail: skipVerificationEmail,
        marketingEmailOptIn: marketingEmailOptIn, beforePublish: beforePublish
      )
    }
  }

  private func performSignup(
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
        await accountProvisioning.flushPendingOnboardingStep1(for: user.id)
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
      // Not for a minor joining by invite: analytics starts off for under-18s (web#2478).
      if case AuthError.accountCreatedButSignInFailed = error,
         !(dateOfBirth.map { COPPAHelper.requiresGuardianInvite($0) } ?? false) {
        OnboardingAnalytics.signupCompleted(role: role)
      }
      // A later step failed after identify: don't let the next account on this device log under this one.
      if identifiedDuringSignup { Analytics.reset() }
      self.parentSignupThisSession = nil
      // Nothing was published, so an account the app already shows stays signed in.
      await returnClientToShownAccount()
      logger.error("Signup failed: \(error.localizedDescription)")
      throw error
    }
  }

  func refreshSession() async throws -> User {
    logger.debug("Refreshing session")
    let generation = accountGeneration
    let refresh = analyticsSettingOrder.refreshStarted()
    do {
      guard let fetched = try await supabaseManager.getCurrentSession() else {
        throw AuthError.serverError("No session after refresh")
      }
      // The answer belongs to whoever was signed in when it was asked for.
      guard generation == accountGeneration else { throw CancellationError() }
      let newSession = analyticsSettingOrder.resolve(fetched, refresh: refresh, shown: session)
      self.session = newSession
      self.user = newSession.user
      // Turned off on another device. Turning it back on waits for the next launch or sign-in.
      if newSession.user.analyticsOptOut == true, !Analytics.isOptedOut {
        Analytics.applyConsent(optOut: true)
      }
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
    analyticsSettingOrder.edited(from: self.user, to: user)
    self.user = user
    if let session = session?.with(user: user) {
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
    // When asked, not at its turn: an answer still in flight belongs to the account being left.
    accountGeneration += 1
    try await inTurn { await self.performLogout() }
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
    let mgr = supabaseManager
    let log = logger

    // Run all Supabase network calls off the main actor so a slow/timed-out
    // refresh (can take up to ~157s on iOS) doesn't block UI input.
    let result = await Task.detached {
      if let saved = savedSession {
        do {
          try await mgr.setSession(accessToken: saved.accessToken, refreshToken: saved.refreshToken)
        } catch {
          log.error("Failed to set saved session: \(error.localizedDescription)")
        }
      }
      // Reads the user's profile row along with the session — one fetch covers both.
      return try await mgr.getCurrentSession()
    }.result

    // Checked before every outcome: a late failure must not clear a newer account's session either.
    guard generation == accountGeneration else { return }

    switch result {
    case .success(let newSession):
      if let fetched = newSession {
        let newSession = fetched.keepingAnalyticsSetting(from: savedSession)
        let updatedUser = newSession.user
        // Flush BEFORE publishing isAuthenticated — see login()'s equivalent comment.
        // Covers a restored/refreshed session for a player who signed up, never had
        // pending_* metadata flushed (e.g. app was killed before login()'s own flush
        // ran), and is only now completing that on relaunch.
        await accountProvisioning.flushPendingOnboardingStep1(for: updatedUser.id)
        guard generation == accountGeneration else { return }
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
        await accountProvisioning.flushPendingOnboardingStep1(for: fallback.user.id)
        guard generation == accountGeneration else { return }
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

// MARK: - Access token

extension AuthManager {
  func currentAccessToken() async -> String? {
    guard let saved = session else { return nil }
    let generation = accountGeneration
    let renewed = try? await supabaseManager.currentAccountToken()
    guard generation == accountGeneration else { return nil }
    // Offline, or a sign-in in progress has already moved the client to another account.
    guard let renewed, renewed.userId == saved.user.id.lowercased() else { return saved.accessToken }
    return renewed.accessToken
  }
}

// MARK: - Account actions

extension AuthManager {
  /// Runs sign-ins and sign-outs one at a time, in the order they were asked for, so the Supabase client, the
  /// Keychain and this object stay on the same account. An action must not start another from inside itself: it
  /// would wait for its own turn.
  private func inTurn(_ action: @escaping @MainActor () async throws -> Void) async throws {
    let previous = lastAccountAction
    let current = Task {
      await previous?.value
      try await action()
    }
    lastAccountAction = Task { _ = await current.result }
    try await current.value
  }

  /// Keeps the Supabase client on the account the app shows after a sign-in fails.
  private func returnClientToShownAccount() async {
    guard let shown = session else { return }
    // Nothing to do when the client is already on this account: its tokens are the newer ones.
    if (try? await supabaseManager.currentAuthUserId()) == shown.user.id.lowercased() { return }
    do {
      try await supabaseManager.setSession(accessToken: shown.accessToken, refreshToken: shown.refreshToken)
    } catch {
      logger.error("Couldn't restore the client session: \(error.localizedDescription)")
    }
  }

  /// Waits for `work` no longer than `signOutPatience`, and returns it, possibly still running.
  @discardableResult
  private func waitBriefly(for work: @escaping @MainActor () async -> Void) async -> Task<Void, Never> {
    let (finished, signal) = AsyncStream.makeStream(of: Void.self)
    let timer = Task { [signOutPatience] in
      try? await Task.sleep(for: signOutPatience)
      signal.finish()
    }
    let running = Task {
      await work()
      timer.cancel()
      signal.finish()
    }
    for await _ in finished {}
    return running
  }

  private func performLogout() async {
    let push = pushNotifications ?? PushNotificationManager.shared
    // Delete device token before clearing user identity
    await waitBriefly { await push.deleteDeviceToken() }
    let request = await waitBriefly { [supabaseManager] in
      do {
        try await supabaseManager.signOut()
      } catch {
        // Ignore sign-out errors and continue with local cleanup
        logger.warning("Sign-out from Supabase failed, local session will be cleared: \(error.localizedDescription)")
      }
    }
    // Ended, and returned, before the next account action starts.
    request.cancel()
    await request.value

    // Again, with the clear below: a request started during the awaits above read the earlier value.
    accountGeneration += 1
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
}
