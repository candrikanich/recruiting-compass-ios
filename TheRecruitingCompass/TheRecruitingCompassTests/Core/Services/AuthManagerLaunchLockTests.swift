import LocalAuthentication
import XCTest
@testable import TheRecruitingCompass

/// Face ID sign-in must lock a session restored at launch before anything can draw the app.
@MainActor
final class AuthManagerLaunchLockTests: XCTestCase {
  nonisolated deinit {}
  private var sut: AuthManager!
  private var supabase: MockSupabaseManager!
  private var biometrics: MockBiometricService!
  private var provisioning: MockAccountProvisioning!

  override func setUp() async throws {
    clearKeychain()
    supabase = MockSupabaseManager()
    biometrics = MockBiometricService()
    provisioning = MockAccountProvisioning()
    sut = AuthManager(
      supabaseManager: supabase, biometricService: biometrics, accountProvisioning: provisioning)
    // init() restores in an unstructured Task; let it finish before a test saves a session.
    while sut.isCheckingSession { await Task.yield() }
  }

  override func tearDown() {
    clearKeychain()
    sut = nil
  }

  private func clearKeychain() {
    for key in ["savedSession", "biometricEnabled"] { try? KeychainHelper.shared.delete(forKey: key) }
  }

  private func saveSession() throws {
    let user = User(
      id: "test-user-id", email: "user@example.com", emailConfirmedAt: nil, fullName: "Sam",
      createdAt: "2024-01-01T00:00:00Z", updatedAt: "2024-01-01T00:00:00Z", role: .player)
    let session = Session(
      accessToken: "token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date.now.timeIntervalSince1970) + 3600, refreshToken: "refresh", user: user)
    try KeychainHelper.shared.save(session, forKey: "savedSession")
    supabase.currentSessionResult = session
  }

  private var route: RootRoute {
    .route(
      isUpdateRequired: false, isCheckingSession: sut.isCheckingSession, isLocked: sut.isLocked,
      isAuthenticated: sut.isAuthenticated)
  }

  func test_launch_withFaceIDOn_isLockedUntilItSucceeds() async throws {
    try saveSession()
    try sut.enableBiometrics()

    await sut.restoreSession()
    XCTAssertEqual(route, .locked)

    try await sut.authenticateWithBiometrics()
    XCTAssertEqual(route, .signedIn)
  }

  func test_theAppIsNeverShown_beforeTheLock() async throws {
    try saveSession()
    try sut.enableBiometrics()
    let locked = expectation(description: "the lock state when the session is published")
    let manager = sut!
    withObservationTracking { _ = manager.isAuthenticated } onChange: {
      MainActor.assumeIsolated {
        XCTAssertTrue(manager.isLocked)
        locked.fulfill()
      }
    }
    await sut.restoreSession()
    await fulfillment(of: [locked], timeout: 1)
  }

  func test_settingUnreadableDuringTheRefresh_isLockedAnyway() async throws {
    try saveSession()
    try sut.enableBiometrics()
    provisioning.onFlush = { try? KeychainHelper.shared.delete(forKey: "biometricEnabled") }

    await sut.restoreSession()
    XCTAssertEqual(route, .locked)
  }

  func test_offlineLaunch_onTheCachedSession_isLockedToo() async throws {
    try saveSession()
    try sut.enableBiometrics()
    supabase.currentSessionError = AuthError.networkError("offline")

    await sut.restoreSession()
    XCTAssertEqual(route, .locked)
  }

  func test_launch_withFaceIDOff_opensTheApp() async throws {
    try saveSession()
    await sut.restoreSession()
    XCTAssertEqual(route, .signedIn)
  }

  func test_launch_withNoSession_isNotLocked() async throws {
    try sut.enableBiometrics()
    await sut.restoreSession()
    XCTAssertEqual(route, .signedOut)
  }

  func test_aFailedOrCancelledCheck_staysLocked() async throws {
    try saveSession()
    try sut.enableBiometrics()
    await sut.restoreSession()

    for error in [BiometricError.cancelled, .failed, .lockout, .notAvailable] {
      biometrics.authenticateResult = .failure(error)
      try? await sut.authenticateWithBiometrics()
      XCTAssertEqual(route, .locked, "\(error)")
    }
  }

  func test_signingOutFromTheLock_leadsToSignIn() async throws {
    try saveSession()
    try sut.enableBiometrics()
    await sut.restoreSession()
    try await sut.logout()

    XCTAssertEqual(route, .signedOut)
    XCTAssertFalse(sut.isLocked)
  }

  func test_requiredUpdate_comesBeforeTheLock() {
    XCTAssertEqual(
      RootRoute.route(isUpdateRequired: true, isCheckingSession: false, isLocked: true, isAuthenticated: true),
      .updateRequired)
  }

  func test_aPromptThatCouldNotAppear_doesNotSignOut() {
    XCTAssertEqual(BiometricError(.notInteractive), .cancelled)
    XCTAssertEqual(BiometricError(.userCancel), .cancelled)
    XCTAssertEqual(BiometricError(.userFallback), .failed)
    XCTAssertEqual(BiometricError(.biometryLockout), .lockout)
  }

  func test_phoneWithNoPasscode_saysFaceIDIsNotAvailable() {
    XCTAssertEqual(BiometricError(.passcodeNotSet), .notAvailable)
  }

  /// iOS refuses to start a check once Face ID is locked out, which must not read as "not set up".
  func test_reasonACheckCouldNotStart_isKept() {
    XCTAssertEqual(BiometricError(cannotStart: LAError(.biometryLockout) as NSError), .lockout)
    XCTAssertEqual(BiometricError(cannotStart: LAError(.biometryNotAvailable) as NSError), .notAvailable)
    XCTAssertEqual(BiometricError(cannotStart: nil), .notAvailable)
  }

  func test_everyFailureExceptCancelling_isExplainedOnTheLock() {
    XCTAssertNil(BiometricError.cancelled.errorDescription)
    for error in [BiometricError.failed, .lockout, .notAvailable] {
      XCTAssertTrue(error.errorDescription?.contains("password") == true, "\(error)")
    }
  }
}
