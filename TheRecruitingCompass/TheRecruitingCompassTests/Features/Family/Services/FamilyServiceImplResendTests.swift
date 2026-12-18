import XCTest
@testable import TheRecruitingCompass

/// A resend is one server-side call that replaces then revokes (web#2298); the client must never revoke first.
@MainActor
final class FamilyServiceImplResendTests: XCTestCase {
  nonisolated deinit {}

  private struct Call {
    let method: String
    let path: String
    let body: [String: Any]?
    let hasBody: Bool
    let authorization: String?
  }

  private final class Captured: @unchecked Sendable {
    var requests: [Call] = []
  }

  private func makeService(
    captured: Captured, status: Int = 200, responseBody: String = "{\"success\":true,\"invitationId\":\"i2\"}"
  ) -> FamilyServiceImpl {
    StubURLProtocol.handler = { request in
      let body = request.httpBody ?? request.httpBodyStream.flatMap { stream -> Data in
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
          let read = stream.read(&buffer, maxLength: buffer.count)
          if read <= 0 { break }
          data.append(buffer, count: read)
        }
        return data
      }
      captured.requests.append(Call(
        method: request.httpMethod ?? "",
        path: request.url?.path ?? "",
        body: body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] },
        hasBody: !(body ?? Data()).isEmpty,
        authorization: request.value(forHTTPHeaderField: "Authorization")
      ))
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
      return (response, Data(responseBody.utf8))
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

  func testResendInvitation_makesOneBodylessPostToTheResendRoute() async throws {
    let captured = Captured()

    try await makeService(captured: captured).resendInvitation(id: "i1")

    XCTAssertEqual(captured.requests.map(\.method), ["POST"])
    XCTAssertEqual(captured.requests.map(\.path), ["/api/family/invitations/i1/resend"])
    XCTAssertEqual(captured.requests.first?.hasBody, false)
    XCTAssertEqual(captured.requests.first?.authorization, "Bearer token")
  }

  func testResendInvitation_neverRevokesOrCallsTheInviteRoute() async throws {
    let captured = Captured()

    try await makeService(captured: captured).resendInvitation(id: "i1")

    XCTAssertFalse(captured.requests.contains { $0.method == "DELETE" })
    XCTAssertFalse(captured.requests.contains { $0.path == "/api/family/invite" })
  }

  func testResendInvitation_serverFailureThrowsTheServersMessage_withoutRevoking() async {
    let cases: [(Int, String)] = [
      (503, "Email sending is paused right now. Try again later."),
      (404, "Invitation not found"),
      (502, "We couldn't send the invitation email. Try again later.")
    ]
    for (status, message) in cases {
      let captured = Captured()
      let service = makeService(captured: captured, status: status, responseBody: "{\"statusMessage\":\"\(message)\"}")

      do {
        try await service.resendInvitation(id: "i1")
        XCTFail("expected \(status) to throw")
      } catch {
        XCTAssertEqual(FamilyError.userMessage(for: error, fallback: "fallback"), message, "status \(status)")
      }
      XCTAssertEqual(captured.requests.map(\.method), ["POST"], "status \(status)")
    }
  }

  // Verbatim shape of web's `throwIfRateLimited` (h3 error body); `ServerErrorMessage` drops this text as a
  // bare reason phrase, but for a resend web's own toast shows it, so the client must too.
  func testResendInvitation_rateLimited429_showsWebsTooManyRequestsText() async {
    let body = """
    {"url":"/api/family/invitations/i1/resend","statusCode":429,"statusMessage":"Too many requests",\
    "message":"Too many requests","data":{"retryAfter":1800}}
    """
    let captured = Captured()
    let service = makeService(captured: captured, status: 429, responseBody: body)

    do {
      try await service.resendInvitation(id: "i1")
      XCTFail("expected 429 to throw")
    } catch {
      XCTAssertEqual(FamilyError.userMessage(for: error, fallback: "fallback"), "Too many requests")
    }
    XCTAssertEqual(captured.requests.map(\.method), ["POST"])
  }
}
