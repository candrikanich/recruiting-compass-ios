import XCTest
@testable import TheRecruitingCompass

final class ParentPlaybookServiceTests: XCTestCase {
  private final class Captured: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [URLRequest] = []
    func record(_ request: URLRequest) { lock.withLock { stored.append(request) } }
    var requests: [URLRequest] { lock.withLock { stored } }
  }

  private var captured = Captured()

  override func setUp() {
    super.setUp()
    captured = Captured()
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func answer(_ body: String, status: Int = 200) {
    let captured = captured
    StubURLProtocol.handler = { request in
      captured.record(request)
      return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
    }
  }

  private func makeService() throws -> ParentPlaybookService {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return ParentPlaybookService(
      session: URLSession(configuration: config), baseURLOverride: try XCTUnwrap(URL(string: "https://example.com")),
      tokenProvider: { "tok" })
  }

  /// `METHOD route body`, with the body's keys sorted.
  private func summary(_ request: URLRequest) throws -> String {
    var body = ""
    if let stream = request.httpBodyStream {
      stream.open()
      defer { stream.close() }
      let object = try JSONSerialization.jsonObject(with: stream)
      let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
      body = try XCTUnwrap(String(bytes: data, encoding: .utf8))
    }
    return "\(request.httpMethod ?? "") \(request.url?.path ?? "") \(body)"
  }

  func test_everyRoute_sendsWebsRequestShape_asTheSignedInParent() async throws {
    let service = try makeService()
    answer(#"{"tip":null}"#)
    _ = try await service.tip(athleteId: "ath-1", today: "2027-01-01")
    answer(#"{"success":true}"#)
    try await service.dismiss(tipId: "school-fit")
    answer(#"{"tipsOn":true}"#)
    _ = try await service.tipsOn()
    try await service.setTipsOn(false)
    answer(#"{"tips":[]}"#)
    _ = try await service.allTips()

    XCTAssertEqual(try captured.requests.map(summary), [
      #"POST /api/parent-playbook/tip {"athleteId":"ath-1","today":"2027-01-01"}"#,
      #"POST /api/parent-playbook/dismiss {"tipId":"school-fit"}"#,
      "GET /api/parent-playbook/settings ",
      #"PATCH /api/parent-playbook/settings {"tipsOn":false}"#,
      "GET /api/parent-playbook/tips "
    ])
    var expectedHeaders = URLRequest(url: try XCTUnwrap(URL(string: "https://example.com")))
    expectedHeaders.addClientHeaders()
    for request in captured.requests {
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
      for (name, value) in expectedHeaders.allHTTPHeaderFields ?? [:] {
        XCTAssertEqual(request.value(forHTTPHeaderField: name), value, name)
      }
    }
    XCTAssertFalse((expectedHeaders.allHTTPHeaderFields ?? [:]).isEmpty)
  }

  func test_tip_readsWebsShape_includingANullLinkAndANullTip() async throws {
    let service = try makeService()
    answer(#"{"tip":{"id":"listen-first","body":"Listen.","link":null}}"#)
    let tip = try await service.tip(athleteId: "a", today: "2027-01-01")
    XCTAssertEqual(tip, ParentTip(id: "listen-first", body: "Listen.", link: nil))

    answer(#"{"tips":[{"id":"school-fit","body":"Fit.","link":{"label":"See your schools","to":"/schools"}}]}"#)
    let all = try await service.allTips()
    XCTAssertEqual(all, [ParentTip(id: "school-fit", body: "Fit.", link: .init(label: "See your schools", to: "/schools"))])

    answer(#"{"tip":null}"#)
    let none = try await service.tip(athleteId: "a", today: "2027-01-01")
    XCTAssertNil(none)
  }

  func test_aRefusal_isAnError() async throws {
    let service = try makeService()
    for status in [401, 403, 404, 500] {
      answer("{}", status: status)
      do {
        _ = try await service.allTips()
        XCTFail("expected a failure for \(status)")
      } catch {
        XCTAssertEqual(error as? ParentPlaybookError, .server(status))
      }
    }
  }
}
