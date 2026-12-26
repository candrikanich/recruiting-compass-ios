import XCTest
@testable import TheRecruitingCompass

/// Pins the wire contract of the only two routes the Inbox may call (server/api/player/profile/contacts.get.ts and
/// contacts/[id]/resolve.post.ts).
final class ProfileInboxAPIClientTests: XCTestCase {
  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func makeClient(baseURL: URL? = URL(string: "https://api.test.invalid")) -> ProfileInboxAPIClient {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return ProfileInboxAPIClient(
      session: URLSession(configuration: config), baseURL: baseURL, tokenProvider: { "tok-1" })
  }

  private func respond(_ status: Int, _ body: String, capture: @escaping @Sendable (URLRequest) -> Void = { _ in }) {
    StubURLProtocol.handler = { request in
      capture(request)
      return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
    }
  }

  private static func body(of request: URLRequest?) -> [String: String]? {
    guard let stream = request?.httpBodyStream else {
      return request?.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] }
    }
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 1024)
    while stream.hasBytesAvailable {
      let count = stream.read(&buffer, maxLength: buffer.count)
      if count <= 0 { break }
      data.append(buffer, count: count)
    }
    return try? JSONSerialization.jsonObject(with: data) as? [String: String]
  }

  func test_fetchInbox_getsTheContactsRouteForTheFamilyWithAuthAndClientHeaders() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    respond(200, #"{"leads":[],"counts":{"interestThisMonth":0,"contactThisMonth":0,"totalThisMonth":0}}"#) { captured = $0 }

    let inbox = try await makeClient().fetchInbox(familyUnitId: "fam-1")

    XCTAssertTrue(inbox.leads.isEmpty)
    XCTAssertEqual(captured?.httpMethod, "GET")
    XCTAssertEqual(captured?.url?.path, "/api/player/profile/contacts")
    XCTAssertEqual(URLComponents(url: try XCTUnwrap(captured?.url), resolvingAgainstBaseURL: false)?.queryItems,
                   [URLQueryItem(name: "familyUnitId", value: "fam-1")])
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "Authorization"), "Bearer tok-1")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
  }

  func test_dismiss_postsDismissedToTheResolveRoute() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    respond(200, #"{"ok":true,"status":"dismissed","interactionId":null}"#) { captured = $0 }

    try await makeClient().dismiss(leadId: "lead-7", familyUnitId: "fam-1")

    XCTAssertEqual(captured?.httpMethod, "POST")
    XCTAssertEqual(captured?.url?.path, "/api/player/profile/contacts/lead-7/resolve")
    XCTAssertEqual(captured?.url?.query, "familyUnitId=fam-1")
    XCTAssertEqual(Self.body(of: captured), ["status": "dismissed"])
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
  }

  func test_resolve_postsTheInteractionId() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    respond(200, #"{"ok":true,"status":"resolved","interactionId":"i-1"}"#) { captured = $0 }

    try await makeClient().resolve(leadId: "lead-7", interactionId: "i-1", familyUnitId: "fam-1")

    XCTAssertEqual(captured?.url?.path, "/api/player/profile/contacts/lead-7/resolve")
    XCTAssertEqual(Self.body(of: captured), ["status": "resolved", "interactionId": "i-1"])
  }

  func test_serverError_throwsWithoutServerText() async {
    respond(500, #"{"statusCode":500,"message":"Failed to resolve lead"}"#)
    do {
      try await makeClient().dismiss(leadId: "l", familyUnitId: "f")
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error as? ProfileInboxError, ProfileInboxError(message: nil))
    }
  }

  func test_subscriptionRequired_carriesTheServersSentence() async {
    respond(402, #"{"statusCode":402,"message":"A subscription is required to manage leads."}"#)
    do {
      try await makeClient().dismiss(leadId: "l", familyUnitId: "f")
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error as? ProfileInboxError, ProfileInboxError(message: "A subscription is required to manage leads."))
    }
  }

  func test_missingBaseURL_throwsBeforeAnyRequest() async {
    nonisolated(unsafe) var requested = false
    respond(200, "{}") { _ in requested = true }
    do {
      _ = try await makeClient(baseURL: nil).fetchInbox(familyUnitId: "f")
      XCTFail("expected throw")
    } catch {
      XCTAssertFalse(requested)
    }
  }
}
