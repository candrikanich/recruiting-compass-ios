import XCTest
@testable import TheRecruitingCompass

/// ios#732: send invite, family setup and invite accept go through the real `FamilyServiceImpl`. A non-2xx
/// response with no usable message must show the caller's own sentence, never a status code. Unlike
/// `FamilyFailureCopyTests` (which feeds `.noServerMessage` straight into a mock), these tests drive the
/// service over a stubbed session, so they fail if the service itself builds the text.
@MainActor
final class FamilyServiceFailureCopyTests: XCTestCase {
  nonisolated deinit {}

  private static let tryAgain = "Check your connection and try again."
  private static let statuses = [400, 403, 409, 500, 502]

  private func makeService(status: Int, body: Data) -> FamilyServiceImpl {
    StubURLProtocol.handler = { request in
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (response, body)
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return FamilyServiceImpl(
      supabaseManager: .shared,
      apiSession: URLSession(configuration: config),
      apiBaseURL: URL(string: "https://api.example.test"),
      accessToken: { "token" }
    )
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func assertSentence(_ shown: String?, _ expected: String, status: Int, line: UInt = #line) {
    XCTAssertEqual(shown, expected, "status \(status)", line: line)
    XCTAssertFalse(shown?.contains("\(status)") ?? false, "status code leaked", line: line)
    XCTAssertFalse(shown?.localizedCaseInsensitiveContains("status") ?? false, line: line)
  }

  /// An empty list means "no invite was sent", which would have a parent send a second one.
  func testPendingInvitations_serverErrorThrowsRatherThanReadingAsNone() async {
    for code in Self.statuses {
      do {
        let invitations = try await makeService(status: code, body: Data()).fetchPendingInvitations()
        XCTFail("\(code) read as \(invitations.count) invitations")
      } catch {
        XCTAssertTrue(error is FamilyError, "\(code) threw \(error), not the service's own failure")
      }
    }
  }

  private func parent() -> User {
    User(
      id: "parent-1", email: "parent@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .parent
    )
  }

  private func authenticated() -> MockAuthManager {
    let auth = MockAuthManager()
    auth.setMockUser(parent())
    auth.isAuthenticated = true
    return auth
  }

  private func sendInviteMessage(status: Int, body: Data) async -> String? {
    let sut = FamilyManagementViewModel(
      familyService: makeService(status: status, body: body), authManager: authenticated(),
      inboundDraftsService: MockInboundDraftsAPIService()
    )
    sut.inviteEmail = "member@example.com"
    await sut.sendEmailInvite()
    return sut.errorMessage
  }

  private func setupMessage(status: Int, body: Data) async -> String? {
    let sut = FamilySetupViewModel(
      familyService: makeService(status: status, body: body), authManager: authenticated()
    ) {}
    await sut.createFamily()
    return sut.errorMessage
  }

  private func acceptMessage(status: Int, body: Data) async -> String? {
    let sut = InviteJoinViewModel(
      token: "invite-token-1", familyService: makeService(status: status, body: body),
      authManager: authenticated(), turnstileTokenProvider: MockTurnstileTokenProvider(),
      profileService: MockProfileService()
    )
    await sut.accept()
    return sut.errorMessage
  }

  func test_sendInvite_noBodyMessage_showsSendSentenceWithoutStatus() async {
    for status in Self.statuses where status != 200 {
      for body in [Data(), Data("{}".utf8), Data("<html>Bad Gateway</html>".utf8)] {
        let shown = await sendInviteMessage(status: status, body: body)
        assertSentence(shown, "Couldn't send the invite. \(Self.tryAgain)", status: status)
      }
    }
  }

  func test_familySetup_noBodyMessage_showsSetupSentenceWithoutStatus() async {
    for status in Self.statuses where status != 409 {
      for body in [Data(), Data("{}".utf8), Data("<html>Bad Gateway</html>".utf8)] {
        let shown = await setupMessage(status: status, body: body)
        assertSentence(shown, "Couldn't set up your family. \(Self.tryAgain)", status: status)
      }
    }
  }

  func test_inviteAccept_noBodyMessage_showsConnectSentenceWithoutStatus() async {
    for status in Self.statuses {
      for body in [Data(), Data("{}".utf8), Data("<html>Bad Gateway</html>".utf8)] {
        let shown = await acceptMessage(status: status, body: body)
        assertSentence(shown, "Couldn't connect you to the family. \(Self.tryAgain)", status: status)
      }
    }
  }

  /// web's create.post.ts sets only `message`; Nitro adds `statusMessage: "Server Error"`.
  func test_nitroShapedBody_showsMessageNotReasonPhrase() async {
    let body = Data(#"{"statusCode":500,"statusMessage":"Server Error","message":"Failed to create family"}"#.utf8)
    let shown = await setupMessage(status: 500, body: body)
    XCTAssertEqual(shown, "Failed to create family")
    XCTAssertNotEqual(shown, "Server Error")
  }

  func test_onlyGenericReasonPhrase_showsEachCallersSentence() async {
    for phrase in ["Server Error", "Internal Server Error", "Bad Gateway", "Conflict"] {
      let body = Data(#"{"statusCode":500,"statusMessage":"\#(phrase)"}"#.utf8)
      let setup = await setupMessage(status: 500, body: body)
      let send = await sendInviteMessage(status: 500, body: body)
      let accept = await acceptMessage(status: 500, body: body)
      assertSentence(setup, "Couldn't set up your family. \(Self.tryAgain)", status: 500)
      assertSentence(send, "Couldn't send the invite. \(Self.tryAgain)", status: 500)
      assertSentence(accept, "Couldn't connect you to the family. \(Self.tryAgain)", status: 500)
    }
  }

  func test_serverMessage_stillShownForEachCaller() async {
    let body = Data(#"{"statusCode":409,"statusMessage":"Invitation is no longer valid"}"#.utf8)
    let send = await sendInviteMessage(status: 409, body: body)
    let setup = await setupMessage(status: 500, body: body)
    let accept = await acceptMessage(status: 409, body: body)
    XCTAssertEqual(send, "Invitation is no longer valid")
    XCTAssertEqual(setup, "Invitation is no longer valid")
    XCTAssertEqual(accept, "Invitation is no longer valid")
  }

  /// A real `message` beats a real `statusMessage` (h3 sets `message` from the route's own text).
  func test_realMessageWinsOverRealStatusMessage() async {
    let body = Data(#"{"statusCode":409,"statusMessage":"Old text","message":"New text"}"#.utf8)
    let setup = await setupMessage(status: 500, body: body)
    let send = await sendInviteMessage(status: 409, body: body)
    let accept = await acceptMessage(status: 409, body: body)
    XCTAssertEqual(setup, "New text")
    XCTAssertEqual(send, "New text")
    XCTAssertEqual(accept, "New text")
  }

  /// The reason-phrase filter must see the trimmed text, or "  Bad Gateway\n" slips past it.
  func test_paddedReasonPhraseIsStillSuppressed() async {
    let body = Data(#"{"statusCode":502,"message":"  Bad Gateway\n"}"#.utf8)
    let setup = await setupMessage(status: 502, body: body)
    let send = await sendInviteMessage(status: 502, body: body)
    let accept = await acceptMessage(status: 502, body: body)
    XCTAssertEqual(setup, "Couldn't set up your family. \(Self.tryAgain)")
    XCTAssertEqual(send, "Couldn't send the invite. \(Self.tryAgain)")
    XCTAssertEqual(accept, "Couldn't connect you to the family. \(Self.tryAgain)")
  }

  /// A whitespace-only `message` is blank, so a real `statusMessage` next to it must still be shown.
  func test_blankMessageFallsThroughToRealStatusMessage() async {
    let body = Data(#"{"statusCode":410,"message":"   ","statusMessage":"This invitation has expired"}"#.utf8)
    let setup = await setupMessage(status: 500, body: body)
    let send = await sendInviteMessage(status: 410, body: body)
    let accept = await acceptMessage(status: 410, body: body)
    XCTAssertEqual(setup, "This invitation has expired")
    XCTAssertEqual(send, "This invitation has expired")
    XCTAssertEqual(accept, "This invitation has expired")
  }

  func test_transportFailure_neverShowsRawSystemText() async {
    StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let service = FamilyServiceImpl(
      supabaseManager: .shared, apiSession: URLSession(configuration: config),
      apiBaseURL: URL(string: "https://api.example.test"), accessToken: { "token" }
    )
    let management = FamilyManagementViewModel(
      familyService: service, authManager: authenticated(), inboundDraftsService: MockInboundDraftsAPIService()
    )
    management.inviteEmail = "member@example.com"
    await management.sendEmailInvite()
    let setup = FamilySetupViewModel(familyService: service, authManager: authenticated()) {}
    await setup.createFamily()

    XCTAssertEqual(management.errorMessage, "Couldn't send the invite. \(Self.tryAgain)")
    XCTAssertEqual(setup.errorMessage, "Couldn't set up your family. \(Self.tryAgain)")
  }
}
