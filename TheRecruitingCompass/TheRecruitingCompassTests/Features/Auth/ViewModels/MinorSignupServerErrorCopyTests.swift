import XCTest
@testable import TheRecruitingCompass

/// ios#731: the 13-17 sign-up path shows designed sentences, never the HTTP reason phrase Nitro puts in
/// `statusMessage` when a route or middleware sets none. Bodies below are the real wire shapes from the web repo
/// (server/middleware/rate-limit.ts, body-size-limit.ts, server/utils/rateLimit.ts `throwIfRateLimited`,
/// server/api/auth/signup-minor.post.ts), driven through the real `GuardianServiceImpl`.
@MainActor
final class MinorSignupServerErrorCopyTests: XCTestCase {
  nonisolated deinit {}

  private static let createAccountFailed = "Couldn't create the account. Check your connection and try again."
  private static let resendFailed = "Couldn't resend the confirmation email. Check your connection and try again."
  private static let loadFailed = "Couldn't load this confirmation link. Check your connection and try again."
  /// What the adult sign-up path shows for a 429 (`AuthError.tooManyAttempts` via `mapAuthError`).
  private static let rateLimited = "Too many login attempts. Wait a few minutes, then try again."

  private enum Body {
    static let rateLimitMiddleware =
      #"{"statusCode":429,"statusMessage":"Too Many Requests","message":"Too Many Requests","#
      + #""data":{"message":"Rate limit exceeded. Please try again later.","retryAfter":42}}"#
    static let throwIfRateLimited =
      #"{"statusCode":429,"statusMessage":"Too many requests","message":"Too many requests","#
      + #""data":{"retryAfter":300}}"#
    static let payloadTooLarge =
      #"{"statusCode":413,"statusMessage":"Payload Too Large","message":"Payload Too Large","#
      + #""data":{"message":"Request body exceeds maximum allowed size of 1 MB","maximum":1048576,"received":2097152}}"#
    static let serverErrorNoMessage = #"{"statusCode":500,"statusMessage":"Server Error"}"#
    static let notJSON = "<html><body>502 Bad Gateway</body></html>"
    static func designed(_ status: Int, _ sentence: String) -> String {
      #"{"statusCode":\#(status),"statusMessage":"\#(sentence)","message":"\#(sentence)"}"#
    }
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    HTTPCookieStorage.shared.cookies?
      .filter { $0.name == "csrf-token" }
      .forEach { HTTPCookieStorage.shared.deleteCookie($0) }
    super.tearDown()
  }

  private func service(status: Int, body: String) -> GuardianServiceImpl {
    let cookie = HTTPCookie(properties: [
      .domain: "test.local", .path: "/", .name: "csrf-token", .value: "test-csrf"])!
    HTTPCookieStorage.shared.setCookie(cookie)
    StubURLProtocol.handler = { request in
      let isCSRF = request.url!.path.hasSuffix("/csrf-token")
      let response = HTTPURLResponse(
        url: request.url!, statusCode: isCSRF ? 200 : status, httpVersion: nil, headerFields: nil)!
      return (response, Data((isCSRF ? "{}" : body).utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return GuardianServiceImpl(
      session: URLSession(configuration: config), baseURLOverride: URL(string: "https://test.local")!)
  }

  private func minorSignupMessage(status: Int, body: String) async -> String? {
    let viewModel = SignupViewModel(
      authManager: MockAuthManager(),
      guardianService: service(status: status, body: body),
      turnstileTokenProvider: MockTurnstileTokenProvider()
    )
    viewModel.selectRole(.player)
    viewModel.firstName = "Owen"
    viewModel.lastName = "Smith"
    viewModel.email = "owen@example.com"
    viewModel.password = "StrongPass123"
    viewModel.confirmPassword = "StrongPass123"
    viewModel.termsAccepted = true
    viewModel.graduationYear = 2029
    viewModel.primarySport = "Soccer"
    viewModel.dateOfBirth = Calendar.current.date(byAdding: .year, value: -15, to: .now)!
    viewModel.guardianEmail = "parent@example.com"
    await viewModel.signup()
    return viewModel.errorMessage
  }

  func test_minorSignup_rateLimitMiddleware429_showsTheAdultRateLimitSentence() async {
    let message = await minorSignupMessage(status: 429, body: Body.rateLimitMiddleware)
    XCTAssertEqual(message, Self.rateLimited)
  }

  func test_minorSignup_throwIfRateLimited429_showsTheAdultRateLimitSentence() async {
    let message = await minorSignupMessage(status: 429, body: Body.throwIfRateLimited)
    XCTAssertEqual(message, Self.rateLimited)
  }

  func test_minorSignup_payloadTooLarge413_showsTheActionSentence() async {
    let message = await minorSignupMessage(status: 413, body: Body.payloadTooLarge)
    XCTAssertEqual(message, Self.createAccountFailed)
  }

  func test_minorSignup_serverErrorWithNoMessage_showsTheActionSentence() async {
    let message = await minorSignupMessage(status: 500, body: Body.serverErrorNoMessage)
    XCTAssertEqual(message, Self.createAccountFailed)
  }

  func test_minorSignup_nonJSONBody_showsTheActionSentence() async {
    let message = await minorSignupMessage(status: 502, body: Body.notJSON)
    XCTAssertEqual(message, Self.createAccountFailed)
  }

  func test_minorSignup_designedServerSentences_stillShow() async {
    let designed: [(Int, String)] = [
      (400, "Your parent or guardian needs a different email address than yours"),
      (403, "Verification failed. Please try again."),
      (500, "Could not create the account. Please try again.")
    ]
    for (status, sentence) in designed {
      let message = await minorSignupMessage(status: status, body: Body.designed(status, sentence))
      XCTAssertEqual(message, sentence)
    }
  }

  private func resendMessage(status: Int, body: String) async -> String? {
    let auth = MockAuthManager()
    auth.setMockSession(Session(
      accessToken: "t", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "r",
      user: User(
        id: "u1", email: "owen@example.com", emailConfirmedAt: nil, fullName: "Owen Smith",
        createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil
      )
    ))
    let viewModel = GuardianStatusViewModel(guardianService: service(status: status, body: body), authManager: auth)
    await viewModel.resend()
    return viewModel.resendMessage
  }

  func test_guardianResend_reasonPhraseAndRateLimit_neverShowRawText() async {
    let cases: [(status: Int, body: String)] = [
      (429, Body.rateLimitMiddleware), (429, Body.throwIfRateLimited), (429, Body.notJSON),
      (500, Body.serverErrorNoMessage), (413, Body.payloadTooLarge)
    ]
    for (status, body) in cases {
      let expected = status == 429 ? Self.rateLimited : Self.resendFailed
      let message = await resendMessage(status: status, body: body)
      XCTAssertEqual(message, expected, "\(status) \(body)")
    }
  }

  /// web server/api/guardian/resend.post.ts `RATE_LIMITED`: a 429 carrying a designed sentence, which h3's
  /// `createError` copies into `message` too. A real sentence beats the shared rate-limit fallback.
  func test_guardianResend_designedRateLimitSentence_showsTheServerSentence() async {
    let sentence = "Too many attempts. Please try again later."
    let message = await resendMessage(status: 429, body: Body.designed(429, sentence))
    XCTAssertEqual(message, sentence)
  }

  func test_guardianClaimLoad_reasonPhrase_neverShowsRawText() async {
    let viewModel = GuardianClaimViewModel(
      token: "t", guardianService: service(status: 500, body: Body.serverErrorNoMessage),
      authManager: MockAuthManager(), turnstileTokenProvider: MockTurnstileTokenProvider()
    )

    await viewModel.load()

    XCTAssertEqual(viewModel.state, .error(Self.loadFailed))
  }
}
