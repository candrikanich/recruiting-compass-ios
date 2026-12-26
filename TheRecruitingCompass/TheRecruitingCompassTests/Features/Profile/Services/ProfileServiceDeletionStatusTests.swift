import XCTest
@testable import TheRecruitingCompass

/// "Nothing pending" clears the date that deletes shared items with the account, so a failure must never look like it.
final class ProfileServiceDeletionStatusTests: XCTestCase {
  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func status(_ code: Int, _ body: String) async throws -> Date? {
    StubURLProtocol.handler = { request in
      XCTAssertEqual(request.url?.path, "/api/account/deletion-status")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok-1")
      return (HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let service = ProfileServiceImpl(
      session: URLSession(configuration: config), baseURL: URL(string: "https://api.test.invalid"),
      tokenProvider: { "tok-1" })
    return try await service.getDeletionStatus()
  }

  private func assertThrows(_ code: Int, _ body: String, line: UInt = #line) async {
    do {
      let date = try await status(code, body)
      XCTFail("expected throw, got \(String(describing: date))", line: line)
    } catch {}
  }

  func test_pendingRequest_returnsItsDate() async throws {
    let expected = Date(timeIntervalSince1970: 1_798_761_600)
    let plain = try await status(200, #"{"deletion_requested_at":"2027-01-01T00:00:00+00:00"}"#)
    let fractional = try await status(200, #"{"deletion_requested_at":"2027-01-01T00:00:00.000Z"}"#)
    XCTAssertEqual(plain, expected)
    XCTAssertEqual(fractional, expected)
  }

  func test_noRequest_returnsNil() async throws {
    let date = try await status(200, #"{"deletion_requested_at":null}"#)
    XCTAssertNil(date)
  }

  func test_serverError_throws() async {
    await assertThrows(500, #"{"deletion_requested_at":null}"#)
  }

  func test_unreadableResponse_throws() async {
    await assertThrows(200, "<html>")
    await assertThrows(200, #"{"deletion_requested_at":"soon"}"#)
  }
}
