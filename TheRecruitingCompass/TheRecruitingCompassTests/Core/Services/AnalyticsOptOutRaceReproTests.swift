import Supabase
import UIKit
import XCTest
@testable import TheRecruitingCompass

private typealias User = TheRecruitingCompass.User
private typealias Session = TheRecruitingCompass.Session

/// ios#956 reproduction. Real `AuthManager`, `SupabaseManager`, Supabase SDK and view models against an
/// in-process fake server; requests are held open to order the overlap. Nothing reaches the network.
/// Tests assert the behaviour the issue asks for, so a failure means the sequence reproduces.
@MainActor
final class AnalyticsOptOutRaceReproTests: XCTestCase {
  nonisolated deinit {}

  private var harness: AnalyticsHarness!
  private var backend: FakeBackend!
  private var sdkStorage: MemoryAuthStorage!
  private var manager: SupabaseManager!
  private var originalSession: Data?
  private var widgetDirectory: URL!

  private var transport: RecordingTransport { harness.transport }
  private static let userA = "aaaaaaaa-0000-0000-0000-000000000001"
  private static let userB = "bbbbbbbb-0000-0000-0000-000000000002"

  override func setUp() async throws {
    // The test host restores any session left in this simulator's Keychain; let it finish first, or its
    // offline fallback applies that account's consent in the middle of a test.
    while AuthManager.shared.isCheckingSession { try await Task.sleep(for: .milliseconds(20)) }
    originalSession = try? JSONEncoder().encode(KeychainHelper.shared.load(Session.self, forKey: "savedSession"))
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    harness = AnalyticsHarness()
    backend = FakeBackend()
    backend.add(Self.userA, email: "a@example.com", name: "Account A", optOut: false)
    backend.add(Self.userB, email: "b@example.com", name: "Account B", optOut: true)
    FakeProtocol.backend = backend
    sdkStorage = MemoryAuthStorage()
    manager = makeManager()
    widgetDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  }

  override func tearDown() async throws {
    backend.releaseHeld()
    FakeProtocol.backend = nil
    harness.restore()
    try? KeychainHelper.shared.delete(forKey: "savedSession")
    if let originalSession, let session = try? JSONDecoder().decode(Session.self, from: originalSession) {
      try? KeychainHelper.shared.save(session, forKey: "savedSession")
    }
  }

  // MARK: - Controls

  func testControl_ordinaryRefresh_publishesTheRow() async throws {
    let auth = await signedIn(Self.userA)
    backend.setName(Self.userA, "Renamed")

    _ = try await auth.refreshSession()

    XCTAssertEqual(auth.user?.fullName, "Renamed")
    XCTAssertEqual(savedUser()?.fullName, "Renamed")
  }

  func testControl_optOutThenOptBackIn_survivesRefreshAndRelaunch() async throws {
    let auth = await signedIn(Self.userA)
    let consent = HeldConsentService(backend: backend, holds: false)
    let sharing = AnalyticsSharingViewModel(authManager: auth, service: consent)

    await sharing.setSharing(false)
    await sharing.setSharing(true)
    _ = try await auth.refreshSession()
    transport.clearRecordedCalls()
    let relaunched = await launch()

    XCTAssertEqual(relaunched.user?.analyticsOptOut, false)
    XCTAssertEqual(transport.identifies.last?.userId, Self.userA)
  }

  func testControl_changeFromAnotherDevice_arrivesOnRefresh() async throws {
    let auth = await signedIn(Self.userA)
    backend.setOptOut(Self.userA, true)

    _ = try await auth.refreshSession()

    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(savedUser()?.analyticsOptOut, true)
  }

  // MARK: - Sequence 1: stale row saved by a refresh that overlaps the opt-out

  func testSeq1a_refreshAnsweredAfterOptOut_keepsTheOptOutInMemoryAndKeychain() async throws {
    let auth = await signedIn(Self.userA)
    transport.clearRecordedCalls()
    let identifiesBefore = transport.identifies.count

    try await optOutDuringRefresh(auth)

    XCTAssertEqual(auth.user?.analyticsOptOut, true, "memory holds the pre-opt-out row")
    XCTAssertEqual(savedUser()?.analyticsOptOut, true, "Keychain holds the pre-opt-out row")
    XCTAssertEqual(transport.optInCount, 0, "opted back in during the same run")
    XCTAssertEqual(transport.identifies.count, identifiesBefore, "identified during the same run")
  }

  func testSeq1b_nextLaunchOffline_neverOptsBackIn() async throws {
    try await optOutDuringRefresh(await signedIn(Self.userA))
    backend.offline = true
    transport.clearRecordedCalls()
    let identifiesBefore = transport.identifies.count

    let relaunched = await launch()

    XCTAssertTrue(relaunched.isAuthenticated, "precondition: cached session is used offline")
    XCTAssertEqual(transport.optInCount, 0, "offline launch opted back in")
    XCTAssertEqual(transport.identifies.count, identifiesBefore, "offline launch identified")
  }

  func testSeq1c_nextLaunchOnlineProfileReadFails_neverOptsBackIn() async throws {
    try await optOutDuringRefresh(await signedIn(Self.userA))
    backend.profileReadFails = true
    transport.clearRecordedCalls()
    let identifiesBefore = transport.identifies.count

    let relaunched = await launch()

    XCTAssertTrue(relaunched.isAuthenticated)
    XCTAssertEqual(transport.optInCount, 0, "metadata-fallback launch opted back in")
    XCTAssertEqual(transport.identifies.count, identifiesBefore, "metadata-fallback launch identified")
  }

  /// The `applyConsent` branch of `refreshAndSaveSession` needs `getCurrentSession` to throw, which with a
  /// profile read failing only happens when the auth metadata carries no role.
  func testSeq1d_nextLaunchOfflineWithoutRoleMetadata_neverOptsBackIn() async throws {
    backend.setMetadataHasRole(false)
    try await optOutDuringRefresh(await signedIn(Self.userA))
    backend.offline = true
    transport.clearRecordedCalls()

    let relaunched = await launch()

    XCTAssertTrue(relaunched.isAuthenticated)
    XCTAssertEqual(transport.optInCount, 0, "cached-session fallback opted back in")
  }

  func testSeq1_control_nextLaunchOnlineReadsTheRow_andStaysOptedOut() async throws {
    try await optOutDuringRefresh(await signedIn(Self.userA))
    transport.clearRecordedCalls()
    let identifiesBefore = transport.identifies.count

    let relaunched = await launch()

    XCTAssertEqual(relaunched.user?.analyticsOptOut, true)
    XCTAssertEqual(transport.optInCount, 0)
    XCTAssertEqual(transport.identifies.count, identifiesBefore)
  }

  /// Without the overlap, the same offline and failed-read launches keep the opt-out.
  func testSeq1_control_noOverlap_offlineAndFailedReadStayOptedOut() async throws {
    let auth = await signedIn(Self.userA)
    await AnalyticsSharingViewModel(authManager: auth, service: HeldConsentService(backend: backend, holds: false))
      .setSharing(false)
    transport.clearRecordedCalls()

    backend.profileReadFails = true
    _ = await launch()
    backend.offline = true
    _ = await launch()

    XCTAssertEqual(transport.optInCount, 0)
  }

  // MARK: - Sequence 2: opt-out answered after an account change

  func testSeq2a_accountAsOptOutAnsweredUnderB_doesNotTouchB() async throws {
    backend.setOptOut(Self.userB, false)
    let (auth, consent, save) = await savingAs(Self.userA, sharing: false)
    try await auth.logout()
    try await login(auth, Self.userB)
    transport.clearRecordedCalls()
    let optOutsBefore = transport.optOutCount

    consent.release()
    await save.value

    XCTAssertEqual(auth.user?.id, Self.userB, "B's signed-in user became A")
    XCTAssertEqual(savedUser()?.id, Self.userB, "B's saved session now holds A's user")
    XCTAssertEqual(transport.optOutCount, optOutsBefore, "A's choice was applied to B")
  }

  func testSeq2b_accountAsOptInAnsweredUnderOptedOutB_neverOptsIn() async throws {
    backend.setOptOut(Self.userA, true)
    let (auth, consent, save) = await savingAs(Self.userA, sharing: true)
    try await auth.logout()
    try await login(auth, Self.userB)
    transport.clearRecordedCalls()

    consent.release()
    await save.value
    Analytics.capture("event_as_b")

    XCTAssertEqual(transport.optInCount, 0, "optIn() for B, whose setting is off")
    XCTAssertTrue(transport.events(named: "event_as_b").isEmpty, "B's event was captured")
    XCTAssertEqual(auth.user?.id, Self.userB)
  }

  func testSeq2c_optInAnsweredWhileSignedOut_appliesToNobody() async throws {
    backend.setOptOut(Self.userA, true)
    let (auth, consent, save) = await savingAs(Self.userA, sharing: true)
    try await auth.logout()
    transport.clearRecordedCalls()

    consent.release()
    await save.value

    XCTAssertNil(auth.user, "the signed-out user is back in memory")
    XCTAssertEqual(transport.optInCount, 0, "optIn() with nobody signed in")
  }

  // MARK: - Sequence 3: refresh finishing after sign-out

  func testSeq3a_refreshAnsweredAfterSignOut_leavesNothingBehind() async throws {
    let auth = await signedIn(Self.userA)

    try await signOutDuringRefresh(auth)

    XCTAssertNil(auth.user, "signed-out user is back in memory")
    XCTAssertNil(auth.session, "signed-out session is back in memory")
    XCTAssertNil(savedUser(), "signed-out session is back in the Keychain")
  }

  func testSeq3b_nextLaunchAfterSuccessfulSignOut_isSignedOut() async throws {
    try await signOutDuringRefresh(await signedIn(Self.userA))
    XCTAssertTrue(backend.isRevoked(Self.userA), "precondition: the server ended the session")

    let relaunched = await launch()

    XCTAssertFalse(relaunched.isAuthenticated, "signed in again after sign-out as \(relaunched.user?.fullName ?? "-")")
  }

  /// What that launch can do: the app says signed in, but the SDK holds no session.
  func testSeq3b_evidence_nextLaunchShowsTheAccountWithoutAnSDKSessionOrLock() async throws {
    try await signOutDuringRefresh(await signedIn(Self.userA))

    let relaunched = await launch()

    XCTAssertTrue(relaunched.isAuthenticated)
    XCTAssertFalse(relaunched.isLocked)
    XCTAssertEqual(relaunched.user?.fullName, "Account A")
    XCTAssertEqual(relaunched.session?.accessToken.isEmpty, false)
    XCTAssertNil(manager.client.auth.currentSession)
  }

  func testSeq3c_signOutRequestFailed_nextLaunchIsSignedOut() async throws {
    backend.logoutFails = true
    try await signOutDuringRefresh(await signedIn(Self.userA))
    backend.logoutFails = false

    let relaunched = await launch()

    XCTAssertFalse(relaunched.isAuthenticated, "signed in again after sign-out")
    XCTAssertNil(manager.client.auth.currentSession, "the SDK got the signed-out tokens back")
  }

  func testSeq3d_control_expiredTokenAtNextLaunch_isSignedOut() async throws {
    try await signOutDuringRefresh(await signedIn(Self.userA))
    var saved = try KeychainHelper.shared.load(Session.self, forKey: "savedSession")
    saved = Session(
      accessToken: saved.accessToken, tokenType: saved.tokenType, expiresIn: saved.expiresIn,
      expiresAt: Int(Date().timeIntervalSince1970) - 60, refreshToken: saved.refreshToken, user: saved.user
    )
    try KeychainHelper.shared.save(saved, forKey: "savedSession")

    let relaunched = await launch()

    XCTAssertFalse(relaunched.isAuthenticated)
    XCTAssertNil(savedUser())
  }

  /// SwiftUI cancels a `.task` when its view leaves the screen, which sign-out causes
  /// (`EmailVerificationBanner`). The server never answers here.
  func testSeq3e_refreshCancelledBySignOut_leavesNothingBehind() async throws {
    let auth = await signedIn(Self.userA)
    backend.holdProfileReads = true
    let refresh = Task { try await auth.refreshSession() }
    await waitUntil { self.backend.heldCount == 1 }
    try await auth.logout()

    refresh.cancel()
    _ = await refresh.result

    XCTAssertNil(savedUser(), "a cancelled refresh wrote the signed-out session to the Keychain")
    XCTAssertNil(auth.user)
  }

  func testSeq3f_refreshAnsweredAfterAccountSwitch_doesNotReplaceB() async throws {
    let auth = await signedIn(Self.userA)
    backend.holdProfileReads = true
    let refresh = Task { try await auth.refreshSession() }
    await waitUntil { self.backend.heldCount == 1 }
    try await auth.logout()
    backend.holdProfileReads = false
    try await login(auth, Self.userB)

    backend.releaseHeld()
    _ = await refresh.result

    XCTAssertEqual(auth.user?.id, Self.userB, "B is shown A's account")
    XCTAssertEqual(savedUser()?.id, Self.userB, "A's session replaced B's in the Keychain")
  }

  // MARK: - Sequence 4: overlap at launch

  func testSeq4_whileLaunchIsReading_nothingCanBeChanged() async throws {
    _ = await signedIn(Self.userA)
    backend.holdProfileReads = true
    let auth = makeAuth()
    await waitUntil { self.backend.heldCount == 1 }
    let consent = HeldConsentService(backend: backend, holds: false)

    await AnalyticsSharingViewModel(authManager: auth, service: consent).setSharing(false)

    XCTAssertNil(auth.user)
    XCTAssertEqual(consent.writes, 0)
    XCTAssertEqual(RootRoute.route(
      isUpdateRequired: false, isCheckingSession: auth.isCheckingSession,
      isLocked: auth.isLocked, isAuthenticated: auth.isAuthenticated
    ), .checkingSession)
    backend.releaseHeld()
  }

  // MARK: - ProfileViewModel.updateUser

  func testProfilePhotoAnsweredAfterAccountSwitch_doesNotLandOnB() async throws {
    let auth = await signedIn(Self.userA)
    let photos = HeldPhotoService()
    let profile = ProfileViewModel(profileService: MockProfileService(), photoService: photos, authManager: auth)
    let upload = Task { await profile.uploadPhoto(UIImage()) }
    await waitUntil { photos.isWaiting }
    try await auth.logout()
    try await login(auth, Self.userB)

    photos.release()
    await upload.value

    XCTAssertNil(auth.user?.profilePhotoUrl, "A's photo is on B's cached account")
    XCTAssertNil(savedUser()?.profilePhotoUrl, "A's photo is in B's saved session")
  }

  // MARK: - Helpers

  private func makeManager() -> SupabaseManager {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [FakeProtocol.self]
    return SupabaseManager(client: SupabaseClient(
      supabaseURL: URL(string: "https://fake.invalid")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(
        auth: .init(storage: sdkStorage, autoRefreshToken: false, emitLocalSessionAsInitialSession: true),
        global: .init(session: URLSession(configuration: config))
      )
    ))
  }

  private func makeAuth() -> AuthManager {
    AuthManager(
      supabaseManager: manager, accountProvisioning: MockAccountProvisioning(),
      widgetSnapshots: WidgetSnapshotStore(directory: widgetDirectory, reloadWidgets: {})
    )
  }

  /// A cold start: new SDK client over the same stored tokens, new `AuthManager`, same Keychain.
  private func launch() async -> AuthManager {
    manager = makeManager()
    let auth = makeAuth()
    await waitUntil(timeout: 30) { !auth.isCheckingSession }
    return auth
  }

  private func signedIn(_ userId: String) async -> AuthManager {
    let auth = await launch()
    do { try await login(auth, userId) } catch { XCTFail("sign-in failed: \(error)") }
    return auth
  }

  private func login(_ auth: AuthManager, _ userId: String) async throws {
    try await auth.login(email: backend.email(userId), password: "pw", captchaToken: "t")
  }

  private func savedUser() -> User? {
    (try? KeychainHelper.shared.load(Session.self, forKey: "savedSession"))?.user
  }

  private func optOutDuringRefresh(_ auth: AuthManager) async throws {
    backend.holdProfileReads = true
    let refresh = Task { try await auth.refreshSession() }
    await waitUntil { self.backend.heldCount == 1 }
    await AnalyticsSharingViewModel(authManager: auth, service: HeldConsentService(backend: backend, holds: false))
      .setSharing(false)
    XCTAssertEqual(savedUser()?.analyticsOptOut, true, "precondition: the opt-out was accepted and saved")
    backend.holdProfileReads = false
    backend.releaseHeld()
    _ = try await refresh.value
  }

  private func signOutDuringRefresh(_ auth: AuthManager) async throws {
    backend.holdProfileReads = true
    let refresh = Task { try await auth.refreshSession() }
    await waitUntil { self.backend.heldCount == 1 }
    try await auth.logout()
    XCTAssertNil(savedUser(), "precondition: sign-out cleared the Keychain")
    backend.holdProfileReads = false
    backend.releaseHeld()
    _ = await refresh.result
  }

  private func savingAs(_ userId: String, sharing: Bool) async -> (AuthManager, HeldConsentService, Task<Void, Never>) {
    let auth = await signedIn(userId)
    let consent = HeldConsentService(backend: backend, holds: true)
    let viewModel = AnalyticsSharingViewModel(authManager: auth, service: consent)
    let save = Task { await viewModel.setSharing(sharing) }
    await waitUntil { consent.isWaiting }
    return (auth, consent, save)
  }

  private func waitUntil(timeout: TimeInterval = 10, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
      guard Date() < deadline else { return XCTFail("timed out waiting") }
      try? await Task.sleep(for: .milliseconds(5))
    }
  }
}

@MainActor
private final class HeldConsentService: AnalyticsConsentManaging {
  private let backend: FakeBackend
  private let holds: Bool
  private var continuation: CheckedContinuation<Void, Never>?
  private(set) var writes = 0
  var isWaiting: Bool { continuation != nil }

  init(backend: FakeBackend, holds: Bool) {
    self.backend = backend
    self.holds = holds
  }

  func setOptOut(_ optOut: Bool, userId: String) async throws {
    writes += 1
    backend.setOptOut(userId, optOut)
    if holds { await withCheckedContinuation { continuation = $0 } }
  }

  func release() {
    continuation?.resume()
    continuation = nil
  }
}

private final class HeldPhotoService: ProfilePhotoManaging, @unchecked Sendable {
  private var continuation: CheckedContinuation<Void, Never>?
  var isWaiting: Bool { continuation != nil }

  @MainActor func upload(image: UIImage, userId: String) async throws -> String {
    await withCheckedContinuation { continuation = $0 }
    return "https://fake.invalid/photo-of-\(userId).jpg"
  }

  func delete(userId: String, currentPhotoURL: String) async throws {}
  func currentPhotoURL(userId: String) async throws -> String? { nil }
  func fullName(userId: String) async throws -> String? { nil }

  @MainActor func release() {
    continuation?.resume()
    continuation = nil
  }
}

private final class MemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
  private let lock = NSLock()
  private var values: [String: Data] = [:]

  func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
  func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
  func remove(key: String) throws { lock.withLock { values[key] = nil } }
}

/// The few GoTrue and PostgREST behaviours these sequences depend on. A held profile read keeps the row as
/// it was when the request arrived.
private final class FakeBackend: @unchecked Sendable {
  struct Account { var email: String; var name: String; var optOut: Bool; var revoked = false }

  private let lock = NSLock()
  private var accounts: [String: Account] = [:]
  private var held: [() -> Void] = []
  private var requests: [String] = []
  private var metadataHasRole = true
  var holdProfileReads = false
  var profileReadFails = false
  var offline = false
  var logoutFails = false

  var heldCount: Int { lock.withLock { held.count } }
  var log: [String] { lock.withLock { requests } }

  func add(_ id: String, email: String, name: String, optOut: Bool) {
    lock.withLock { accounts[id] = Account(email: email, name: name, optOut: optOut) }
  }
  func email(_ id: String) -> String { lock.withLock { accounts[id]?.email ?? "" } }
  func setOptOut(_ id: String, _ value: Bool) { lock.withLock { accounts[id]?.optOut = value } }
  func setName(_ id: String, _ value: String) { lock.withLock { accounts[id]?.name = value } }
  func setMetadataHasRole(_ value: Bool) { lock.withLock { metadataHasRole = value } }
  func isRevoked(_ id: String) -> Bool { lock.withLock { accounts[id]?.revoked ?? false } }

  func releaseHeld() {
    let pending = lock.withLock { defer { held = [] }; return held }
    pending.forEach { $0() }
  }

  func handle(_ request: URLRequest, respond: @escaping (Int, Any) -> Void, fail: @escaping (URLError) -> Void) {
    guard !offline else { return fail(URLError(.notConnectedToInternet)) }
    let path = request.url?.path ?? ""
    let query = request.url?.query ?? ""
    lock.withLock { requests.append("\(request.httpMethod ?? "") \(path)") }
    let bearer = (request.value(forHTTPHeaderField: "Authorization") ?? "").replacingOccurrences(of: "Bearer ", with: "")
    let bearerId = Self.subject(of: bearer)

    switch path {
    case "/auth/v1/token" where query.contains("grant_type=password"):
      let email = Self.body(of: request)["email"] as? String
      guard let id = lock.withLock({ accounts.first { $0.value.email == email }?.key }) else { return respond(400, [:]) }
      lock.withLock { accounts[id]?.revoked = false }
      respond(200, sessionJSON(id))
    case "/auth/v1/token":
      let token = Self.body(of: request)["refresh_token"] as? String ?? ""
      let id = String(token.dropFirst("refresh-".count))
      guard !isRevoked(id) else { return respond(400, ["code": "refresh_token_not_found", "msg": "revoked"]) }
      respond(200, sessionJSON(id))
    case "/auth/v1/user":
      guard let bearerId, !isRevoked(bearerId) else {
        return respond(403, ["code": "session_not_found", "msg": "revoked"])
      }
      respond(200, userJSON(bearerId))
    case "/auth/v1/logout":
      guard !logoutFails else { return respond(500, ["msg": "boom"]) }
      if let bearerId { lock.withLock { accounts[bearerId]?.revoked = true } }
      respond(204, [String: Any]())
    case "/rest/v1/users" where request.httpMethod == "GET":
      // PostgREST accepts a JWT until it expires, signed out or not. The anon key sees no rows.
      guard !profileReadFails, let bearerId else { return respond(500, ["message": "unavailable"]) }
      let row = rowJSON(bearerId)
      if holdProfileReads {
        lock.withLock { held.append { respond(200, row) } }
      } else {
        respond(200, row)
      }
    default:
      respond(401, ["message": "denied"])
    }
  }

  private func account(_ id: String) -> Account { lock.withLock { accounts[id]! } }

  private func rowJSON(_ id: String) -> [String: Any] {
    let account = account(id)
    return [
      "id": id, "email": account.email, "full_name": account.name, "role": "player",
      "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z",
      "analytics_opt_out": account.optOut
    ]
  }

  private func userJSON(_ id: String) -> [String: Any] {
    let account = account(id)
    var metadata: [String: Any] = ["full_name": account.name]
    if lock.withLock({ metadataHasRole }) { metadata["role"] = "player" }
    return [
      "id": id, "email": account.email, "aud": "authenticated", "app_metadata": [String: Any](),
      "user_metadata": metadata, "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z"
    ]
  }

  private func sessionJSON(_ id: String) -> [String: Any] {
    let expiresAt = Int(Date().timeIntervalSince1970) + 3600
    let claims = try! JSONSerialization.data(withJSONObject: ["sub": id, "exp": expiresAt])
    let payload = claims.base64EncodedString().replacingOccurrences(of: "=", with: "")
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    return [
      "access_token": "eyJhbGciOiJIUzI1NiJ9.\(payload).sig", "token_type": "bearer", "expires_in": 3600,
      "expires_at": expiresAt, "refresh_token": "refresh-\(id)", "user": userJSON(id)
    ]
  }

  private static func subject(of token: String) -> String? {
    let parts = token.split(separator: ".")
    guard parts.count == 3 else { return nil }
    var base64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while base64.count % 4 != 0 { base64 += "=" }
    guard let data = Data(base64Encoded: base64),
          let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
    return claims["sub"] as? String
  }

  private static func body(of request: URLRequest) -> [String: Any] {
    var data = request.httpBody ?? Data()
    if data.isEmpty, let stream = request.httpBodyStream {
      stream.open()
      var buffer = [UInt8](repeating: 0, count: 4096)
      while stream.hasBytesAvailable {
        let count = stream.read(&buffer, maxLength: buffer.count)
        guard count > 0 else { break }
        data.append(buffer, count: count)
      }
      stream.close()
    }
    return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
  }
}

private final class FakeProtocol: URLProtocol, @unchecked Sendable {
  nonisolated(unsafe) static var backend: FakeBackend?
  private let lock = NSLock()
  private var stopped = false

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let backend = Self.backend, let url = request.url else {
      client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
      return
    }
    backend.handle(request, respond: { [self] status, json in
      guard !lock.withLock({ stopped }) else { return }
      let response = HTTPURLResponse(
        url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"]
      )!
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: json))
      client?.urlProtocolDidFinishLoading(self)
    }, fail: { [self] error in
      client?.urlProtocol(self, didFailWithError: error)
    })
  }

  override func stopLoading() { lock.withLock { stopped = true } }
}
