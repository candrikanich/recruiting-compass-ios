import XCTest
@testable import TheRecruitingCompass

final class DashboardVisitServiceTests: XCTestCase {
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

  private static func body(of request: URLRequest) throws -> [String: String] {
    let stream = try XCTUnwrap(request.httpBodyStream)
    stream.open()
    defer { stream.close() }
    return try XCTUnwrap(JSONSerialization.jsonObject(with: stream) as? [String: String])
  }

  private func makeService(
    tokenProvider: @escaping @Sendable () async throws -> String = { "tok" }
  ) throws -> DashboardVisitService {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return DashboardVisitService(
      session: URLSession(configuration: config), baseURLOverride: try XCTUnwrap(URL(string: "https://example.com")),
      tokenProvider: tokenProvider)
  }

  func test_visit_readsTheServersSummary() async throws {
    answer("""
    {"summary":{"awaySince":"2026-12-02T17:00:00+00:00","coachEmails":2,"familyInteractions":3,"events":1,\
    "deadlines":0,"offerDeadlines":4}}
    """)
    let summary = try await makeService().recordVisit(athleteId: "ath-1", today: "2026-12-21")
    XCTAssertEqual(summary, AwaySummary(
      awaySince: "2026-12-02T17:00:00+00:00", coachEmails: 2, familyInteractions: 3, events: 1, deadlines: 0,
      offerDeadlines: 4))
    let request = try XCTUnwrap(captured.requests.first)
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(request.url?.path, "/api/dashboard/visit")
    XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
    XCTAssertEqual(try Self.body(of: request), ["athleteId": "ath-1", "today": "2026-12-21"])
  }

  /// The app can stay open for days, so a token kept from launch would be refused.
  func test_everyRequest_asksForTheCurrentToken() async throws {
    let captured = captured
    let service = try makeService(tokenProvider: { "tok-\(captured.requests.count)" })
    answer(#"{"summary":null}"#)
    _ = try await service.recordVisit(athleteId: "ath-1", today: "2026-12-21")
    _ = try await service.recordVisit(athleteId: "ath-1", today: "2026-12-25")
    try await service.dismissSummary()
    XCTAssertEqual(
      captured.requests.map { $0.value(forHTTPHeaderField: "Authorization") },
      ["Bearer tok-0", "Bearer tok-1", "Bearer tok-2"])
  }

  func test_noToken_failsWithoutARequest() async throws {
    let service = try makeService(tokenProvider: { throw URLError(.userAuthenticationRequired) })
    answer(#"{"success":true}"#)
    do {
      try await service.dismissSummary()
      XCTFail("expected a failure")
    } catch {}
    XCTAssertTrue(captured.requests.isEmpty)
  }

  func test_visit_nullIsNothingToShow() async throws {
    answer(#"{"summary":null}"#)
    let summary = try await makeService().recordVisit(athleteId: "ath-1", today: "2026-12-21")
    XCTAssertNil(summary)
  }

  func test_visit_anUnreadableAnswerIsAFailure() async throws {
    let service = try makeService()
    for (body, status) in [("<html>", 200), (#"{"summary":{"coachEmails":1}}"#, 200), ("{}", 500), ("{}", 404)] {
      answer(body, status: status)
      do {
        _ = try await service.recordVisit(athleteId: "ath-1", today: "2026-12-21")
        XCTFail("expected a failure for \(status) \(body)")
      } catch {}
    }
  }

  func test_dismiss_postsAndReportsARefusal() async throws {
    let service = try makeService()
    answer(#"{"success":true}"#)
    try await service.dismissSummary()
    XCTAssertEqual(captured.requests.first?.url?.path, "/api/dashboard/visit/dismiss")
    XCTAssertEqual(captured.requests.first?.httpMethod, "POST")
    answer("{}", status: 500)
    do {
      try await service.dismissSummary()
      XCTFail("expected a failure")
    } catch {
      XCTAssertEqual(error as? DashboardVisitError, .server(500))
    }
  }
}
