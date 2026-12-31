import Supabase
import XCTest
@testable import TheRecruitingCompass

private typealias User = TheRecruitingCompass.User
private typealias Session = TheRecruitingCompass.Session

/// Real `AuthManager`, `SupabaseManager` and Supabase SDK against an in-process fake server, so a test can
/// hold one request open and change the signed-in account before it answers. Nothing leaves the process.
@MainActor
class AccountChangeTestCase: XCTestCase {
  nonisolated deinit {}

  static let userA = "aaaaaaaa-0000-0000-0000-000000000001"
  static let userB = "bbbbbbbb-0000-0000-0000-000000000002"

  private(set) var harness: AnalyticsHarness!
  private(set) var backend: FakeAccountBackend!
  private(set) var manager: SupabaseManager!
  private var sdkStorage: MemoryAuthStorage!
  private var keychainBefore: [String: Data] = [:]
  private var widgetDirectory: URL!
  private static let keychainKeys = ["savedSession", "biometricEnabled"]

  var transport: RecordingTransport { harness.transport }

  override func setUp() async throws {
    // The test host restores whatever session this simulator holds; let it finish before touching analytics.
    while AuthManager.shared.isCheckingSession { try await Task.sleep(for: .milliseconds(20)) }
    keychainBefore = [:]
    if let session = try? KeychainHelper.shared.load(Session.self, forKey: "savedSession") {
      keychainBefore["savedSession"] = try JSONEncoder().encode(session)
    }
    if let enabled = try? KeychainHelper.shared.load(Bool.self, forKey: "biometricEnabled") {
      keychainBefore["biometricEnabled"] = try JSONEncoder().encode(enabled)
    }
    clearKeychain()
    harness = AnalyticsHarness()
    backend = FakeAccountBackend()
    backend.add(Self.userA, email: "a@example.com", name: "Account A")
    backend.add(Self.userB, email: "b@example.com", name: "Account B")
    FakeAccountProtocol.backend = backend
    sdkStorage = MemoryAuthStorage()
    manager = makeManager()
    widgetDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  }

  override func tearDown() async throws {
    backend.releaseAll()
    FakeAccountProtocol.backend = nil
    harness.restore()
    clearKeychain()
    if let data = keychainBefore["savedSession"] {
      try KeychainHelper.shared.save(JSONDecoder().decode(Session.self, from: data), forKey: "savedSession")
    }
    if let data = keychainBefore["biometricEnabled"] {
      try KeychainHelper.shared.save(JSONDecoder().decode(Bool.self, from: data), forKey: "biometricEnabled")
    }
  }

  private func clearKeychain() {
    for key in Self.keychainKeys { try? KeychainHelper.shared.delete(forKey: key) }
  }

  private func makeManager() -> SupabaseManager {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [FakeAccountProtocol.self]
    return SupabaseManager(client: SupabaseClient(
      supabaseURL: URL(string: "https://fake.invalid")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(
        auth: .init(storage: sdkStorage, autoRefreshToken: false, emitLocalSessionAsInitialSession: true),
        global: .init(session: URLSession(configuration: config))
      )
    ))
  }

  /// A new SDK client over the same stored tokens and a new `AuthManager`, whose `init` starts a restore.
  func startLaunch(
    provisioning: any AccountProvisioning = MockAccountProvisioning(),
    biometrics: (any BiometricServiceProtocol)? = nil,
    pushNotifications: (any PushNotificationManaging)? = nil,
    signOutPatience: Duration = .seconds(10)
  ) -> AuthManager {
    manager = makeManager()
    return AuthManager(
      supabaseManager: manager, biometricService: biometrics, accountProvisioning: provisioning,
      signOutPatience: signOutPatience,
      widgetSnapshots: WidgetSnapshotStore(directory: widgetDirectory, reloadWidgets: {}),
      pushNotifications: pushNotifications
    )
  }

  func launch(
    provisioning: any AccountProvisioning = MockAccountProvisioning(),
    biometrics: (any BiometricServiceProtocol)? = nil,
    pushNotifications: (any PushNotificationManaging)? = nil,
    signOutPatience: Duration = .seconds(10)
  ) async -> AuthManager {
    let auth = startLaunch(
      provisioning: provisioning, biometrics: biometrics, pushNotifications: pushNotifications,
      signOutPatience: signOutPatience
    )
    await finishedChecking(auth)
    return auth
  }

  func finishedChecking(_ auth: AuthManager) async {
    await waitUntil(timeout: 40) { !auth.isCheckingSession }
  }

  func signedIn(
    _ userId: String, provisioning: any AccountProvisioning = MockAccountProvisioning()
  ) async throws -> AuthManager {
    let auth = await launch(provisioning: provisioning)
    try await login(auth, userId)
    return auth
  }

  func login(_ auth: AuthManager, _ userId: String) async throws {
    try await auth.login(email: backend.email(userId), password: "pw", captchaToken: "t")
  }

  var savedSessionUserId: String? { savedSession?.user.id }

  var savedSession: TheRecruitingCompass.Session? {
    try? KeychainHelper.shared.load(Session.self, forKey: "savedSession")
  }

  /// Whose tokens the Supabase client itself holds.
  var clientUserId: String? { manager.client.auth.currentSession?.user.id.uuidString.lowercased() }

  func session(for userId: String, _ tokenPrefix: String = "refresh") -> TheRecruitingCompass.Session {
    let user = User(
      id: userId, email: "x@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player
    )
    return Session(
      accessToken: "token-\(userId)", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "\(tokenPrefix)-\(userId)", user: user
    )
  }

  func heldRefresh(_ auth: AuthManager) async -> Task<TheRecruitingCompass.User, Error> {
    backend.hold(.profileRow)
    let refresh = Task { try await auth.refreshSession() }
    await waitForHeld(.profileRow)
    return refresh
  }

  func finish(
    _ refresh: Task<TheRecruitingCompass.User, Error>
  ) async -> Result<TheRecruitingCompass.User, Error> {
    backend.release(.profileRow)
    return await refresh.result
  }

  func waitForHeld(_ endpoint: FakeAccountBackend.Endpoint) async {
    await waitUntil { self.backend.isHolding(endpoint) }
  }

  func waitUntil(timeout: TimeInterval = 10, _ condition: @escaping @MainActor () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
      guard Date() < deadline else { return XCTFail("timed out waiting") }
      try? await Task.sleep(for: .milliseconds(5))
    }
  }
}

final class MemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
  private let lock = NSLock()
  private var values: [String: Data] = [:]

  func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
  func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
  func remove(key: String) throws { lock.withLock { values[key] = nil } }
}

/// The few GoTrue and PostgREST behaviours these tests depend on. A held answer is built from the state at
/// the time the request arrived.
final class FakeAccountBackend: @unchecked Sendable {
  enum Endpoint: Hashable { case profileRow, tokenCheck, signOut, tokenRefresh, deviceRemoval }

  private struct Account { var email: String; var name: String; var verified = false; var optOut = false }

  private let lock = NSLock()
  private var accounts: [String: Account] = [:]
  private var sessions: [Int: String] = [:]
  private var revoked: Set<Int> = []
  private var holdNext: Set<Endpoint> = []
  private var held: [Endpoint: () -> Void] = [:]
  private var sessionCount = 0

  var offline = false
  /// Drops the connection on the first `/logout` and answers any repeat with `session_not_found`.
  var signOutLosesAnswer = false
  private(set) var signOutRequests = 0
  private(set) var deviceOwners: Set<String> = []
  /// The `user_id` of each device row saved, in order.
  private(set) var deviceSaves: [String] = []
  var signOutFails = false
  var tokenLifetime = 3600
  var tokenRefreshFails = false
  var failingRows: Set<String> = []
  var failingTokenChecks: Set<String> = []
  var metadataHasRole = true

  func add(_ id: String, email: String, name: String) {
    lock.withLock { accounts[id] = Account(email: email, name: name) }
  }
  func email(_ id: String) -> String { lock.withLock { accounts[id]?.email ?? "" } }
  func setName(_ id: String, _ name: String) { lock.withLock { accounts[id]?.name = name } }
  func setOptOut(_ id: String, _ optOut: Bool) { lock.withLock { accounts[id]?.optOut = optOut } }
  func markVerified(_ id: String) { lock.withLock { accounts[id]?.verified = true } }

  /// Holds the next request to `endpoint` only; later ones answer at once.
  func hold(_ endpoint: Endpoint) { lock.withLock { _ = holdNext.insert(endpoint) } }
  func isHolding(_ endpoint: Endpoint) -> Bool { lock.withLock { held[endpoint] != nil } }
  func release(_ endpoint: Endpoint) { lock.withLock { held.removeValue(forKey: endpoint) }?() }
  func releaseAll() {
    let pending = lock.withLock { defer { held = [:]; holdNext = [] }; return Array(held.values) }
    pending.forEach { $0() }
  }

  private func answer(_ endpoint: Endpoint, _ send: @escaping () -> Void) {
    let isHeld = lock.withLock {
      guard holdNext.remove(endpoint) != nil else { return false }
      held[endpoint] = send
      return true
    }
    if !isHeld { send() }
  }

  func handle(_ request: URLRequest, respond: @escaping (Int, Any) -> Void, fail: @escaping (URLError) -> Void) {
    guard !offline else { return fail(URLError(.notConnectedToInternet)) }
    switch request.url?.path ?? "" {
    case "/auth/v1/token": token(request, respond, fail)
    case "/auth/v1/user": tokenCheck(request, respond)
    case "/auth/v1/logout" where signOutLosesAnswer: lossySignOut(request, respond, fail)
    case "/auth/v1/logout": signOut(request, respond)
    case "/rest/v1/device_tokens": deviceTokens(request, respond)
    case "/rest/v1/users" where request.httpMethod == "GET": profileRow(request, respond)
    default: respond(401, ["message": "denied"])
    }
  }

  private func token(
    _ request: URLRequest, _ respond: @escaping (Int, Any) -> Void, _ fail: @escaping (URLError) -> Void
  ) {
    let body = Self.body(of: request)
    if let email = body["email"] as? String {
      let id = lock.withLock { accounts.first { $0.value.email == email }?.key }
      guard let id else { return respond(400, [:]) }
      return respond(200, newSession(for: id))
    }
    if tokenRefreshFails { return answer(.tokenRefresh) { fail(URLError(.notConnectedToInternet)) } }
    let sid = Int((body["refresh_token"] as? String ?? "").dropFirst("refresh-".count)) ?? 0
    guard let id = lock.withLock({ revoked.contains(sid) ? nil : sessions[sid] }) else {
      return respond(400, ["code": "refresh_token_not_found", "msg": "revoked"])
    }
    respond(200, newSession(for: id))
  }

  private func tokenCheck(_ request: URLRequest, _ respond: @escaping (Int, Any) -> Void) {
    guard let claims = Self.claims(of: request), !lock.withLock({ revoked.contains(claims.sid) }) else {
      return respond(403, ["code": "session_not_found", "msg": "revoked"])
    }
    let status = failingTokenChecks.contains(claims.sub) ? 500 : 200
    let user = userJSON(claims.sub)
    answer(.tokenCheck) { respond(status, user) }
  }

  private func signOut(_ request: URLRequest, _ respond: @escaping (Int, Any) -> Void) {
    guard !signOutFails else { return respond(500, ["msg": "unavailable"]) }
    if let claims = Self.claims(of: request) {
      let thisDeviceOnly = request.url?.query?.contains("scope=local") == true
      lock.withLock {
        revoked.formUnion(thisDeviceOnly ? [claims.sid] : Set(sessions.filter { $0.value == claims.sub }.keys))
      }
    }
    answer(.signOut) { respond(204, [String: Any]()) }
  }

  private func lossySignOut(
    _ request: URLRequest, _ respond: @escaping (Int, Any) -> Void, _ fail: @escaping (URLError) -> Void
  ) {
    let isFirst = lock.withLock {
      signOutRequests += 1
      return signOutRequests == 1
    }
    guard isFirst else { return respond(403, ["code": "session_not_found", "error_code": "session_not_found", "msg": "gone"]) }
    answer(.signOut) { fail(URLError(.networkConnectionLost)) }
  }

  private func deviceTokens(_ request: URLRequest, _ respond: @escaping (Int, Any) -> Void) {
    guard let owner = Self.claims(of: request)?.sub else { return respond(401, ["message": "denied"]) }
    guard request.httpMethod == "DELETE" else {
      let userId = Self.body(of: request)["user_id"] as? String ?? ""
      lock.withLock {
        deviceOwners.insert(owner)
        deviceSaves.append(userId)
      }
      return respond(201, [String: Any]())
    }
    answer(.deviceRemoval) { [self] in
      lock.withLock { _ = deviceOwners.remove(owner) }
      respond(204, [String: Any]())
    }
  }

  /// Like RLS: a row is visible only to its own account. PostgREST does not check for revoked sessions.
  private func profileRow(_ request: URLRequest, _ respond: @escaping (Int, Any) -> Void) {
    let query = request.url?.query?.lowercased() ?? ""
    guard let claims = Self.claims(of: request), query.contains(claims.sub),
          !failingRows.contains(claims.sub) else { return respond(500, ["message": "unavailable"]) }
    let account = lock.withLock { accounts[claims.sub]! }
    let row: [String: Any] = [
      "id": claims.sub, "email": account.email, "full_name": account.name, "role": "player",
      "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z", "analytics_opt_out": account.optOut,
      "email_verified_at": account.verified ? "2026-01-02T00:00:00Z" : NSNull()
    ]
    answer(.profileRow) { [failingRows = { self.failingRows.contains(claims.sub) }] in
      failingRows() ? respond(500, ["message": "unavailable"]) : respond(200, row)
    }
  }

  private func userJSON(_ id: String) -> [String: Any] {
    let account = lock.withLock { accounts[id]! }
    var metadata: [String: Any] = ["full_name": account.name]
    if metadataHasRole { metadata["role"] = "player" }
    return [
      "id": id, "email": account.email, "aud": "authenticated", "app_metadata": [String: Any](),
      "user_metadata": metadata, "created_at": "2026-01-01T00:00:00Z", "updated_at": "2026-01-01T00:00:00Z"
    ]
  }

  private func newSession(for id: String) -> [String: Any] {
    let sid = lock.withLock {
      sessionCount += 1
      sessions[sessionCount] = id
      return sessionCount
    }
    let expiresAt = Int(Date().timeIntervalSince1970) + tokenLifetime
    let claims = try! JSONSerialization.data(withJSONObject: ["sub": id, "sid": sid, "exp": expiresAt])
    let payload = Self.base64URL(claims)
    let header = Self.base64URL(Data(#"{"alg":"HS256"}"#.utf8))
    return [
      "access_token": "\(header).\(payload).sig", "token_type": "bearer", "expires_in": tokenLifetime,
      "expires_at": expiresAt, "refresh_token": "refresh-\(sid)", "user": userJSON(id)
    ]
  }

  private static func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "=", with: "")
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
  }

  private static func claims(of request: URLRequest) -> (sub: String, sid: Int)? {
    let parts = (request.value(forHTTPHeaderField: "Authorization") ?? "").split(separator: ".")
    guard parts.count == 3 else { return nil }
    var base64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while base64.count % 4 != 0 { base64 += "=" }
    guard let data = Data(base64Encoded: base64),
          let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let sub = claims["sub"] as? String, let sid = claims["sid"] as? Int else { return nil }
    return (sub, sid)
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

private final class FakeAccountProtocol: URLProtocol, @unchecked Sendable {
  nonisolated(unsafe) static var backend: FakeAccountBackend?
  private let lock = NSLock()
  private var stopped = false

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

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
