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
