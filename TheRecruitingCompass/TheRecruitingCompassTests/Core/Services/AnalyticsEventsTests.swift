import PostHog
import SwiftUI
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class AnalyticsEventsTests: XCTestCase {
  nonisolated deinit {}
  private var harness: AnalyticsHarness!
  private var transport: RecordingTransport { harness.transport }

  override func setUp() {
    super.setUp()
    harness = AnalyticsHarness()
  }

  override func tearDown() {
    harness.restore()
    harness = nil
    super.tearDown()
  }

  private func makeAuthManager() -> (AuthManager, MockSupabaseManager) {
    let supabase = MockSupabaseManager()
    supabase.signUpResult = .success((user: userMock(), session: nil))
    return (AuthManager(supabaseManager: supabase, biometricService: MockBiometricService()), supabase)
  }

  private func userMock(id: String = "user-1", role: UserRole? = .parent) -> User {
    User(
      id: id, email: "pat@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: role,
      analyticsOptOut: false
    )
  }

  // MARK: - identify carries an opaque ID only

  func testIdentify_sendsNoEmailOrDirectIdentifier() {
    Analytics.identify(user: userMock())

    let sent = transport.identifies.first
    XCTAssertEqual(sent?.userId, "user-1")
    let keys = Set(sent?.properties.keys.map { $0 } ?? [])
    XCTAssertEqual(keys, ["platform", "role"], "identify may carry only platform and role")
  }

  // MARK: - signup_completed

  func testSignup_firesSignupCompletedOnceWithRoleOnly() async throws {
    let (auth, _) = makeAuthManager()

    try await auth.signup(
      email: "pat@example.com", password: "password123", fullName: "Pat Doe",
      role: .parent, familyCode: nil, captchaToken: "t"
    )

    let fired = transport.events(named: "signup_completed")
    XCTAssertEqual(fired.count, 1)
    XCTAssertEqual(fired.first?.properties["role"] as? String, "parent")
    XCTAssertEqual(Set(fired.first?.properties.keys.map { $0 } ?? []), ["role", "platform"])
    XCTAssertEqual(transport.order.last, "reset", "no session yet, so no identity may be left behind")
  }

  func testSignup_failure_doesNotFireSignupCompleted() async {
    let (auth, supabase) = makeAuthManager()
    supabase.signUpResult = .failure(AuthError.serverError("nope"))

    try? await auth.signup(
      email: "pat@example.com", password: "password123", fullName: "Pat Doe",
      role: .parent, familyCode: nil, captchaToken: "t"
    )

    XCTAssertTrue(transport.events(named: "signup_completed").isEmpty)
  }

  // MARK: - parent onboarding

  func testParentWizard_startedFiresOnceEvenAcrossViewModelInstances() {
    let auth = MockAuthManager()
    auth.setMockUser(userMock())
    func makeViewModel() -> ParentOnboardingWizardViewModel {
      ParentOnboardingWizardViewModel(
        familyService: MockFamilyService(), authManager: auth, onboardingService: MockOnboardingService()
      )
    }

    makeViewModel().trackOnboardingStarted()
    makeViewModel().trackOnboardingStarted()

    let fired = transport.events(named: "onboarding_v2_started")
    XCTAssertEqual(fired.count, 1)
    XCTAssertEqual(fired.first?.properties["role"] as? String, "parent")
  }

  func testOnboardingStarted_playerFiresOncePerUserEvenIfTaskRerun() {
    let player = User(
      id: "p-1", email: "p@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player
    )

    OnboardingAnalytics.onboardingStarted(user: player)
    OnboardingAnalytics.onboardingStarted(user: player)

    XCTAssertEqual(transport.events(named: "onboarding_v2_started").count, 1)
    XCTAssertEqual(transport.events(named: "onboarding_v2_started").first?.properties["role"] as? String, "player")
  }

  func testOnboardingStarted_unknownRoleSendsNothingThenFiresOnceRoleKnown() {
    let noRole = User(
      id: "p-2", email: "p@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: nil
    )
    OnboardingAnalytics.onboardingStarted(user: noRole)
    OnboardingAnalytics.onboardingStarted(user: nil)
    XCTAssertTrue(transport.events(named: "onboarding_v2_started").isEmpty, "never guess a role")

    OnboardingAnalytics.onboardingStarted(role: .player, userId: "p-2")

    XCTAssertEqual(transport.events(named: "onboarding_v2_started").count, 1)
  }

  func testIdentify_unsetsStoredEmailOnExistingProfiles() {
    Analytics.identify(user: userMock(id: "user-1", role: nil))

    XCTAssertEqual(transport.unsets, [["email"]])
  }

  func testSignupWithSession_identifiesBeforeSignupCompleted() async throws {
    let (auth, supabase) = makeAuthManager()
    let session = Session(
      accessToken: "a", tokenType: "bearer", expiresIn: 3600, expiresAt: 4_000_000_000,
      refreshToken: "r", user: userMock()
    )
    supabase.signUpResult = .success((user: userMock(), session: session))

    try await auth.signup(
      email: "pat@example.com", password: "password123", fullName: "Pat Doe",
      role: .parent, familyCode: nil, captchaToken: "t"
    )

    XCTAssertEqual(transport.identifies.map(\.userId), ["user-1"])
    XCTAssertEqual(transport.identifies.first?.properties["role"] as? String, "parent")
    XCTAssertEqual(transport.events(named: "signup_completed").count, 1)
    XCTAssertEqual(transport.order.first, "identify", "identify must precede signup_completed")
  }

  func testStep1Complete_carriesNoSportOrGraduationYear() {
    OnboardingAnalytics.step1Complete()
    let fired = transport.events(named: "onboarding_v2_step1_complete")
    XCTAssertEqual(fired.count, 1)
    XCTAssertEqual(Set(fired.first?.properties.keys.map { $0 } ?? []), ["platform"])
  }

  func testOnboardingAnalytics_schoolAddedCarriesNoSchoolName() {
    OnboardingAnalytics.schoolAdded()

    XCTAssertEqual(transport.events(named: "onboarding_v2_school_added").first?.properties.keys.sorted(), ["platform"])
  }

  // MARK: - hostile cases (from verifier)

  func testSignup_accountCreatedButSignInFailed_stillCountsNewAccount() async {
    let (auth, supabase) = makeAuthManager()
    supabase.signUpResult = .failure(AuthError.accountCreatedButSignInFailed("sign-in failed"))

    try? await auth.signup(
      email: "a@example.com", password: "password123", fullName: "A B",
      role: .parent, familyCode: nil, captchaToken: "t"
    )

    XCTAssertEqual(transport.events(named: "signup_completed").count, 1)
    XCTAssertEqual(transport.events(named: "signup_completed").first?.properties["role"] as? String, "parent")
  }

  // An invited 13-17: analytics starts off for under-18s (web#2478).
  func testInvitedMinorSignup_signInFailed_sendsNothing() async {
    let (auth, supabase) = makeAuthManager()
    supabase.signUpResult = .failure(AuthError.accountCreatedButSignInFailed("sign-in failed"))
    let birthday = Calendar.current.date(byAdding: .year, value: -15, to: .now)!

    try? await auth.signup(
      email: "a@example.com", password: "password123", fullName: "A B", role: .player, familyCode: nil,
      dateOfBirth: COPPAHelper.makeDateOfBirthFormatter().string(from: birthday), captchaToken: "t"
    )

    XCTAssertTrue(transport.events(named: "signup_completed").isEmpty)
  }

  func testAdultPlayerSignup_reportsPlayerRole() async throws {
    let (auth, _) = makeAuthManager()

    try await auth.signup(
      email: "e@example.com", password: "password123", fullName: "E F",
      role: .player, familyCode: nil, captchaToken: "t"
    )

    XCTAssertEqual(transport.events(named: "signup_completed").first?.properties["role"] as? String, "player")
  }

  func testMinorSignupFailure_firesNoSignupCompleted() async {
    let guardian = MockGuardianService()
    guardian.shouldThrowSignupMinorError = true
    guardian.mockErrorToThrow = GuardianServiceError.server(400, message: "nope")
    let sut = SignupViewModel(
      authManager: MockAuthManager(), guardianService: guardian, turnstileTokenProvider: MockTurnstileTokenProvider()
    )
    sut.selectRole(.player)
    sut.firstName = "John"; sut.lastName = "Doe"; sut.email = "j@example.com"
    sut.password = "StrongPass123"; sut.confirmPassword = "StrongPass123"; sut.termsAccepted = true
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "g@example.com"
    sut.graduationYear = 2028; sut.primarySport = "Soccer"

    await sut.signup()

    XCTAssertEqual(sut.errorMessage, "nope", "must reach the guardian call")
    XCTAssertTrue(transport.events(named: "signup_completed").isEmpty)
  }

  func testPlayerOnboardingComplete_carriesRoleAndItemCount() {
    OnboardingAnalytics.onboardingComplete(role: .player, completedItems: 2)

    let fired = transport.events(named: "onboarding_v2_complete").first
    XCTAssertEqual(fired?.properties["role"] as? String, "player")
    XCTAssertEqual(fired?.properties["completedItems"] as? Int, 2)
  }

  func testChecklistItemCompleted_carriesRoleOfSignedInUser() async {
    let manager = NuxProgressManager(service: MockNuxProgressService(), roleProvider: { .parent })
    await manager.load(userId: "user-1")

    manager.completeItem(.sport)
    await manager.waitForPendingSaves()

    let fired = transport.events(named: "checklist_item_completed")
    XCTAssertEqual(fired.count, 1)
    XCTAssertEqual(fired.first?.properties["role"] as? String, "parent")
  }

  // MARK: - stale person properties (email on upgraded installs)

  func testConfig_doesNotPreloadFeatureFlags() {
    XCTAssertFalse(Analytics.makeConfig(key: "phc_test").preloadFeatureFlags)
  }

  func testSetup_startsSDKWithoutFlagPreloadThenClearsPersistedProperties() {
    var configs: [PostHogConfig] = []

    Analytics.setup(key: "phc_test") { config in
      configs.append(config)
      self.transport.recordOrder("startSDK")
    }

    XCTAssertEqual(configs.count, 1)
    XCTAssertEqual(configs.first?.preloadFeatureFlags, false)
    XCTAssertEqual(transport.order, ["startSDK", "clearPersisted"], "clear must run after the SDK starts")
  }

  func testSetup_withNoKeyStartsNothing() {
    var started = false

    Analytics.setup(key: "") { _ in started = true }

    XCTAssertFalse(started)
    XCTAssertEqual(transport.clearPersistedCount, 0)
  }

  // MARK: - role is pinned at each call site

  func testSignup_accountCreatedButSignInFailed_reportsThePlayerRole() async {
    let (auth, supabase) = makeAuthManager()
    supabase.signUpResult = .failure(AuthError.accountCreatedButSignInFailed("sign-in failed"))

    try? await auth.signup(
      email: "a@example.com", password: "password123", fullName: "A B",
      role: .player, familyCode: nil, captchaToken: "t"
    )

    XCTAssertEqual(transport.events(named: "signup_completed").first?.properties["role"] as? String, "player")
  }

  func testChecklistItemCompleted_unknownRoleIsOmittedNotGuessed() async {
    let manager = NuxProgressManager(service: MockNuxProgressService(), roleProvider: { nil })
    await manager.load(userId: "user-1")

    manager.completeItem(.sport)
    await manager.waitForPendingSaves()

    let fired = transport.events(named: "checklist_item_completed")
    XCTAssertEqual(fired.count, 1)
    XCTAssertNil(fired.first?.properties["role"])
  }

  // MARK: - checklist analytics follow a successful save (ios#729)

  func testChecklistItemCompleted_notFiredWhenSaveFails() async {
    let service = MockNuxProgressService()
    service.shouldThrowOnSave = true
    let manager = NuxProgressManager(service: service, roleProvider: { .parent }, errorReporter: { _ in })
    await manager.load(userId: "user-1")

    manager.completeItem(.sport)
    await manager.waitForPendingSaves()

    XCTAssertTrue(transport.events(named: "checklist_item_completed").isEmpty)
  }

  func testChecklistItemCompleted_notFiredBeforeTheSaveReturns() async {
    let service = MockNuxProgressService()
    let gate = AsyncGate()
    service.saveGate = { await gate.wait() }
    let manager = NuxProgressManager(service: service, roleProvider: { .parent })
    await manager.load(userId: "user-1")

    manager.completeItem(.sport)
    let reachedServer = await gate.untilEntered()

    XCTAssertTrue(reachedServer)
    XCTAssertTrue(transport.events(named: "checklist_item_completed").isEmpty)
    gate.open()
    await manager.waitForPendingSaves()
    XCTAssertEqual(transport.events(named: "checklist_item_completed").count, 1)
  }

  func testChecklistDismissed_firesOnceAfterSuccessAndNeverAfterFailure() async {
    let service = MockNuxProgressService()
    let manager = NuxProgressManager(service: service, roleProvider: { .parent }, errorReporter: { _ in })
    await manager.load(userId: "user-1")

    service.shouldThrowOnSave = true
    manager.dismissChecklist()
    await manager.waitForPendingSaves()
    XCTAssertTrue(transport.events(named: "checklist_dismissed").isEmpty)

    service.shouldThrowOnSave = false
    manager.dismissChecklist()
    await manager.waitForPendingSaves()
    XCTAssertEqual(transport.events(named: "checklist_dismissed").count, 1)
  }

  func testChecklistItemCompleted_notFiredForASaveThatFinishesAfterSignOut() async {
    let service = MockNuxProgressService()
    let gate = AsyncGate()
    service.saveGate = { await gate.wait() }
    let manager = NuxProgressManager(service: service, roleProvider: { .player })
    await manager.load(userId: "user-a")

    manager.completeItem(.sport)
    _ = await gate.untilEntered()
    manager.reset()
    gate.open()
    for _ in 0..<100 { await Task.yield() }

    XCTAssertTrue(transport.events(named: "checklist_item_completed").isEmpty)
  }

  func testChecklistEvents_waitForAHeldSaveToSucceed() async {
    let service = MockNuxProgressService()
    service.shouldThrowOnFetch = true
    let manager = NuxProgressManager(service: service, roleProvider: { .parent })
    await manager.load(userId: "user-1")

    manager.completeItem(.sport)
    manager.dismissChecklist()
    await manager.waitForPendingSaves()

    XCTAssertTrue(transport.events(named: "checklist_item_completed").isEmpty)
    XCTAssertTrue(transport.events(named: "checklist_dismissed").isEmpty)

    service.shouldThrowOnFetch = false
    await manager.load(userId: "user-1")
    await manager.waitForPendingSaves()

    XCTAssertEqual(transport.events(named: "checklist_item_completed").count, 1)
    XCTAssertEqual(transport.events(named: "checklist_dismissed").count, 1)
  }

  func testWizardView_appearingReportsParentOnboardingStarted() throws {
    let auth = MockAuthManager()
    auth.setMockUser(userMock())
    let viewModel = ParentOnboardingWizardViewModel(
      familyService: MockFamilyService(), authManager: auth, onboardingService: MockOnboardingService()
    )
    let window = UIWindow(frame: UIScreen.main.bounds)
    window.rootViewController = UIHostingController(rootView: ParentOnboardingWizardView(viewModel: viewModel))
    window.makeKeyAndVisible()
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    defer { window.isHidden = true }

    XCTAssertEqual(transport.events(named: "onboarding_v2_started").count, 1)
  }

  // MARK: - hostile cases (verifier round 2)

  private func minorSignupViewModel(auth: MockAuthManager) -> SignupViewModel {
    let sut = SignupViewModel(
      authManager: auth, guardianService: MockGuardianService(), turnstileTokenProvider: MockTurnstileTokenProvider()
    )
    sut.selectRole(.player)
    sut.firstName = "John"; sut.lastName = "Doe"; sut.email = "j@example.com"
    sut.password = "StrongPass123"; sut.confirmPassword = "StrongPass123"; sut.termsAccepted = true
    sut.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    sut.guardianEmail = "g@example.com"
    sut.graduationYear = 2028; sut.primarySport = "Soccer"
    return sut
  }

  // Analytics starts off for under-18s (web#2478), even when the sign-in after signup fails.
  func testMinorAccountCreated_sessionStepFails_sendsNothingAndStaysOff() async {
    let auth = MockAuthManager()
    auth.shouldThrowEstablishSessionError = true
    let sut = minorSignupViewModel(auth: auth)

    await sut.signup()

    XCTAssertEqual(auth.establishSessionCallCount, 1, "must reach the session step")
    XCTAssertNotNil(sut.errorMessage)
    XCTAssertTrue(transport.events(named: "signup_completed").isEmpty)
    XCTAssertTrue(Analytics.isOptedOut)
  }

  func testOnboardingStarted_secondAccountOnSameDeviceStillCounts() {
    OnboardingAnalytics.onboardingStarted(role: .player, userId: "first-user")
    OnboardingAnalytics.onboardingStarted(role: .parent, userId: "second-user")

    let fired = transport.events(named: "onboarding_v2_started")
    XCTAssertEqual(fired.count, 2)
    XCTAssertEqual(fired.last?.properties["role"] as? String, "parent")
  }

  func testNoDirectIdentifierInAnyCapturedProperty() async throws {
    let supabase = MockSupabaseManager()
    let session = Session(
      accessToken: "a", tokenType: "bearer", expiresIn: 3600, expiresAt: 4_000_000_000,
      refreshToken: "r", user: userMock()
    )
    supabase.signUpResult = .success((user: userMock(), session: session))
    let auth = AuthManager(supabaseManager: supabase, biometricService: MockBiometricService())
    try await auth.signup(
      email: "pat@example.com", password: "password123", fullName: "Pat Doe",
      role: .parent, familyCode: nil, captchaToken: "t"
    )
    await minorSignupViewModel(auth: MockAuthManager()).signup()

    let values = transport.events.flatMap { $0.properties.values.map { "\($0)" } }
      + transport.identifies.flatMap { $0.properties.values.map { "\($0)" } }
    for needle in ["pat@example.com", "Pat", "Doe", "John", "j@example.com", "g@example.com"] {
      XCTAssertFalse(values.contains { $0.contains(needle) }, "leaked \(needle)")
    }
  }

  // MARK: - identity hygiene around signup

  func testSignupFailingAfterIdentify_resetsSoNextAccountIsNotMisattributed() async {
    let (auth, supabase) = makeAuthManager()
    let session = Session(
      accessToken: "a", tokenType: "bearer", expiresIn: 3600, expiresAt: 4_000_000_000,
      refreshToken: "r", user: userMock()
    )
    supabase.signUpResult = .success((user: userMock(), session: session))

    do {
      try await auth.signup(
        email: "pat@example.com", password: "password123", fullName: "Pat Doe",
        role: .parent, familyCode: nil, captchaToken: "t",
        beforePublish: { throw AuthError.serverError("invite acceptance failed") }
      )
      XCTFail("expected the beforePublish failure to abort signup")
    } catch {
      XCTAssertEqual(transport.identifies.count, 1)
      XCTAssertEqual(transport.resetCount, 1, "must drop the identity of an account that never signed in")
      XCTAssertEqual(transport.order.last, "reset")
    }
  }

  func testSignupWithoutSession_identifiesForTheEventThenLeavesDeviceAnonymous() async throws {
    let (auth, _) = makeAuthManager()

    try await auth.signup(
      email: "pat@example.com", password: "password123", fullName: "Pat Doe",
      role: .parent, familyCode: nil, captchaToken: "t"
    )

    XCTAssertEqual(transport.order.prefix(3), ["identify", "signup_completed", "reset"])
  }

  func testIdentify_unsetsEmailOncePerUserNotOnEveryLaunch() {
    Analytics.identify(user: userMock(id: "user-1", role: nil))
    Analytics.identify(user: userMock(id: "user-1", role: nil))
    Analytics.identify(user: userMock(id: "user-2", role: nil))

    XCTAssertEqual(transport.unsets.count, 2, "once for each of the two users")
  }

  func testOnboardingStartedTracking_firesWhenRoleResolvesAfterAppearing() throws {
    let box = UserBox()
    let window = UIWindow(frame: UIScreen.main.bounds)
    window.rootViewController = UIHostingController(rootView: TrackingHost(box: box))
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    XCTAssertTrue(transport.events(named: "onboarding_v2_started").isEmpty, "role unknown yet")

    box.user = User(
      id: "late-1", email: "p@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player
    )
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    XCTAssertEqual(transport.events(named: "onboarding_v2_started").count, 1)
  }

  // MARK: - role known at appear, and role on login/establishSession identify

  private func user(_ id: String, role: UserRole?) -> User {
    User(
      id: id, email: "x@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: role,
      analyticsOptOut: false
    )
  }

  private func session(for user: User) -> Session {
    Session(
      accessToken: "a", tokenType: "bearer", expiresIn: 3600, expiresAt: 4_000_000_000,
      refreshToken: "r", user: user
    )
  }

  func testTracking_roleKnownAtAppear_firesOnce() {
    let window = UIWindow(frame: UIScreen.main.bounds)
    window.rootViewController = UIHostingController(
      rootView: Color.clear.modifier(OnboardingStartedTracking(user: user("known-1", role: .player)))
    )
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))

    let started = transport.events(named: "onboarding_v2_started")
    XCTAssertEqual(started.count, 1)
    XCTAssertEqual(started.first?.properties["role"] as? String, "player")
  }

  func testLogin_identifiesWithRole() async throws {
    let supabase = MockSupabaseManager()
    let signedIn = user("login-1", role: .player)
    supabase.signInResult = .success((user: signedIn, session: session(for: signedIn)))
    let auth = AuthManager(supabaseManager: supabase, biometricService: MockBiometricService())

    try await auth.login(email: "x@example.com", password: "password123", captchaToken: "t")

    XCTAssertEqual(transport.identifies.map(\.userId), ["login-1"])
    XCTAssertEqual(transport.identifies.first?.properties["role"] as? String, "player")
    XCTAssertNil(transport.identifies.first?.properties["email"])
  }

  func testEstablishSession_identifiesWithRole() async throws {
    let supabase = MockSupabaseManager()
    let minor = user("minor-1", role: .player)
    supabase.signInWithTokenHashResult = .success((user: minor, session: session(for: minor)))
    let auth = AuthManager(supabaseManager: supabase, biometricService: MockBiometricService())

    try await auth.establishSession(fromTokenHash: "hash")

    XCTAssertEqual(transport.identifies.first?.properties["role"] as? String, "player")
  }

  func testPendingSignupThenSignedInSignup_identityEndsOnSecondAccount() async throws {
    let supabase = MockSupabaseManager()
    let auth = AuthManager(supabaseManager: supabase, biometricService: MockBiometricService())
    supabase.signUpResult = .success((user: user("pending-1", role: .parent), session: nil))
    try await auth.signup(
      email: "a@example.com", password: "password123", fullName: "A A",
      role: .parent, familyCode: nil, captchaToken: "t"
    )
    let second = user("live-2", role: .player)
    supabase.signUpResult = .success((user: second, session: session(for: second)))
    try await auth.signup(
      email: "b@example.com", password: "password123", fullName: "B B",
      role: .player, familyCode: nil, captchaToken: "t"
    )

    XCTAssertEqual(transport.order, ["identify", "signup_completed", "reset", "identify", "signup_completed"])
    XCTAssertEqual(transport.identifies.map(\.userId), ["pending-1", "live-2"])
  }
}

@Observable
@MainActor
private final class UserBox {
  var user: User?
}

private struct TrackingHost: View {
  let box: UserBox
  var body: some View {
    Color.clear.modifier(OnboardingStartedTracking(user: box.user))
  }
}
