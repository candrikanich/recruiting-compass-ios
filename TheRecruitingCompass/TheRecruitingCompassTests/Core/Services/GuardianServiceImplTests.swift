import XCTest
@testable import TheRecruitingCompass

/// Reuses the `StubURLProtocol` pattern from PublicProfileServiceImplTests/AthleteMessagesServiceTests.
final class GuardianServiceImplTests: XCTestCase {
  override func tearDown() {
    StubURLProtocol.handler = nil
    HTTPCookieStorage.shared.cookies?
      .filter { $0.name == "csrf-token" }
      .forEach { HTTPCookieStorage.shared.deleteCookie($0) }
    super.tearDown()
  }

  private func makeSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return URLSession(configuration: config)
  }

  private func seedCSRFCookie() {
    let cookie = HTTPCookie(properties: [
      .domain: "test.local", .path: "/", .name: "csrf-token", .value: "test-csrf"])!
    HTTPCookieStorage.shared.setCookie(cookie)
  }

  /// A guardian-free signup's real wire response (server/api/auth/signup-minor.post.ts's
  /// `{ ok: true, guardianEmail: null, guardianEmailSent: false, tokenHash }` shape) must
  /// decode successfully, not throw — `SignupMinorResult.guardianEmail` is optional for
  /// exactly this reason.
  func test_signupMinor_decodesGuardianFreeResponse() async throws {
    seedCSRFCookie()
    StubURLProtocol.handler = { request in
      if request.url!.path.hasSuffix("/csrf-token") {
        return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data("{}".utf8))
      }
      let body = Data(#"{"ok":true,"guardianEmail":null,"guardianEmailSent":false,"tokenHash":"hash-1"}"#.utf8)
      return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, body)
    }
    let svc = GuardianServiceImpl(
      session: makeSession(), baseURLOverride: URL(string: "https://test.local")!)

    let result = try await svc.signupMinor(
      email: "player@example.com", password: "StrongPass123", firstName: "Owen", lastName: "Smith",
      dateOfBirth: "2011-01-01", guardianEmail: nil, captchaToken: "tok",
      graduationYear: nil, primarySport: nil, gender: nil, zipCode: nil)

    XCTAssertTrue(result.ok)
    XCTAssertNil(result.guardianEmail)
    XCTAssertFalse(result.guardianEmailSent)
  }

  func test_signupMinor_decodesGuardianProvidedResponse() async throws {
    seedCSRFCookie()
    StubURLProtocol.handler = { request in
      if request.url!.path.hasSuffix("/csrf-token") {
        return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data("{}".utf8))
      }
      let body = Data(#"{"ok":true,"guardianEmail":"parent@example.com","guardianEmailSent":true}"#.utf8)
      return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, body)
    }
    let svc = GuardianServiceImpl(
      session: makeSession(), baseURLOverride: URL(string: "https://test.local")!)

    let result = try await svc.signupMinor(
      email: "player@example.com", password: "StrongPass123", firstName: "Owen", lastName: "Smith",
      dateOfBirth: "2011-01-01", guardianEmail: "parent@example.com", captchaToken: "tok",
      graduationYear: nil, primarySport: nil, gender: nil, zipCode: nil)

    XCTAssertEqual(result.guardianEmail, "parent@example.com")
    XCTAssertTrue(result.guardianEmailSent)
  }

  private func acceptBody(consentAccepted: Bool) async throws -> (json: [String: Any], contentType: String?) {
    seedCSRFCookie()
    var sent: Data?
    var contentType: String?
    StubURLProtocol.handler = { request in
      if !request.url!.path.hasSuffix("/csrf-token") {
        sent = Self.body(of: request)
        contentType = request.value(forHTTPHeaderField: "Content-Type")
      }
      return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
              Data(#"{"success":true,"familyUnitId":"f1"}"#.utf8))
    }
    let svc = GuardianServiceImpl(session: makeSession(), baseURLOverride: URL(string: "https://test.local")!)
    _ = try await svc.acceptClaim(token: "tok", accessToken: "a", consentAccepted: consentAccepted)
    let json = sent.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    return (json ?? [:], contentType)
  }

  private func stubConfirm(
    status: Int, body: String, onRequest: @escaping (URLRequest) -> Void = { _ in }
  ) -> GuardianServiceImpl {
    seedCSRFCookie()
    StubURLProtocol.handler = { request in
      if request.url!.path.hasSuffix("/csrf-token") {
        return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                Data("{}".utf8))
      }
      onRequest(request)
      return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!,
              Data(body.utf8))
    }
    return GuardianServiceImpl(session: makeSession(), baseURLOverride: URL(string: "https://test.local")!)
  }

  func test_fetchPendingConfirmations_readsAthletesWithAndWithoutNames() async throws {
    var seen: URLRequest?
    let svc = stubConfirm(
      status: 200,
      body: #"{"athletes":[{"id":"a1","name":"Alex Athlete"},{"id":"a2","name":null}],"emailVerified":false}"#,
      onRequest: { seen = $0 })
    let result = try await svc.fetchPendingConfirmations(accessToken: "tok")
    XCTAssertEqual(result, PendingConfirmations(
      athletes: [.init(id: "a1", name: "Alex Athlete"), .init(id: "a2", name: nil)], emailVerified: false))
    XCTAssertEqual(seen?.url?.path, "/api/guardian/confirm")
    XCTAssertEqual(seen?.httpMethod, "GET")
    XCTAssertEqual(seen?.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
    XCTAssertEqual(seen?.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
  }

  func test_confirmAthlete_postsTheAthleteAndConsentAsGiven() async throws {
    for consent in [true, false] {
      var seen: URLRequest?
      var sent: Data?
      let svc = stubConfirm(status: 200, body: #"{"success":true}"#) {
        seen = $0
        sent = Self.body(of: $0)
      }
      try await svc.confirmAthlete(accessToken: "tok", playerId: "a1", consentAccepted: consent)
      let json = sent.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
      XCTAssertEqual(seen?.url?.path, "/api/guardian/confirm")
      XCTAssertEqual(seen?.httpMethod, "POST")
      XCTAssertEqual(seen?.value(forHTTPHeaderField: "x-csrf-token"), "test-csrf")
      XCTAssertEqual(json?.keys.sorted(), ["consentAccepted", "playerId"])
      XCTAssertEqual(json?["playerId"] as? String, "a1")
      XCTAssertEqual(json?["consentAccepted"] as? Bool, consent)
    }
  }

  func test_confirmAthlete_namesEveryRefusalCode() async {
    let codes = [
      "CONSENT_REQUIRED", "GUARDIAN_EMAIL_NOT_VERIFIED", "NOT_IN_PLAYER_FAMILY", "GUARDIAN_NOT_PARENT",
      "PLAYER_NOT_ELIGIBLE"
    ]
    XCTAssertEqual(GuardianConfirmRefusal.allCases.map(\.rawValue), codes)
    for code in codes {
      let svc = stubConfirm(status: 409, body: #"{"statusMessage":"No.","data":{"code":"\#(code)"}}"#)
      do {
        try await svc.confirmAthlete(accessToken: "tok", playerId: "a1", consentAccepted: true)
        XCTFail("Expected \(code)")
      } catch {
        XCTAssertEqual(error as? GuardianConfirmRefusal, GuardianConfirmRefusal(rawValue: code), code)
      }
    }
  }

  func test_confirmAthlete_anUnknownCodeIsAServerError() async {
    let svc = stubConfirm(status: 400, body: #"{"statusMessage":"No.","data":{"code":"TERMS_VERSION_REQUIRED"}}"#)
    do {
      try await svc.confirmAthlete(accessToken: "tok", playerId: "a1", consentAccepted: true)
      XCTFail("Expected a failure")
    } catch {
      guard case GuardianServiceError.server(400, _) = error else { return XCTFail("\(error)") }
    }
  }

  /// `URLSession` hands a protocol the body as a stream.
  private static func body(of request: URLRequest) -> Data? {
    guard let stream = request.httpBodyStream else { return request.httpBody }
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 1024)
    while stream.hasBytesAvailable {
      let count = stream.read(&buffer, maxLength: buffer.count)
      guard count > 0 else { break }
      data.append(buffer, count: count)
    }
    return data
  }

  func test_acceptClaim_sendsConsentAsGiven() async throws {
    for given in [true, false] {
      let sent = try await acceptBody(consentAccepted: given)

      XCTAssertEqual(sent.json["consentAccepted"] as? Bool, given)
      XCTAssertEqual(sent.json.count, 1)
      XCTAssertEqual(sent.contentType, "application/json")
    }
  }

  func test_acceptClaim_consentRequired_keepsTheServerSentence() async {
    seedCSRFCookie()
    let sentence = "Please tick the box to agree before confirming."
    StubURLProtocol.handler = { request in
      let isCSRF = request.url!.path.hasSuffix("/csrf-token")
      let body = #"{"statusCode":400,"statusMessage":"\#(sentence)","message":"\#(sentence)","#
        + #""data":{"code":"CONSENT_REQUIRED"}}"#
      return (HTTPURLResponse(url: request.url!, statusCode: isCSRF ? 200 : 400, httpVersion: nil, headerFields: nil)!,
              Data((isCSRF ? "{}" : body).utf8))
    }
    let svc = GuardianServiceImpl(session: makeSession(), baseURLOverride: URL(string: "https://test.local")!)

    do {
      _ = try await svc.acceptClaim(token: "tok", accessToken: "a", consentAccepted: true)
      XCTFail("Expected a 400")
    } catch {
      XCTAssertEqual((error as? GuardianServiceError)?.message(fallback: "fallback"), sentence)
    }
  }
}
