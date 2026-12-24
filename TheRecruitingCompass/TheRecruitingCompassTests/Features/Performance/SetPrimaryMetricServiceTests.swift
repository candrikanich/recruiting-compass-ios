import Supabase
import XCTest
@testable import TheRecruitingCompass

/// `set_primary_metric` returns nothing, and an update an access rule hides changes no row without an error, so the
/// service reads the metric back before anyone is told it changed (ios#932).
@MainActor
final class SetPrimaryMetricServiceTests: XCTestCase {
  nonisolated deinit {}

  private final class Captured: @unchecked Sendable {
    var paths: [String] = []
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func service(readBack: String, captured: Captured = Captured()) -> PerformanceServiceImpl {
    StubURLProtocol.handler = { request in
      let path = request.url?.path ?? ""
      captured.paths.append(path)
      let response = HTTPURLResponse(
        url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
      return (response, Data(path.contains("/rpc/") ? "".utf8 : readBack.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let client = SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    )
    return PerformanceServiceImpl(supabaseManager: SupabaseManager(client: client))
  }

  func testChanged_succeedsAfterReadingBack() async throws {
    let captured = Captured()
    try await service(readBack: "[{\"is_primary\":true}]", captured: captured).setPrimaryMetric(id: "p1")
    XCTAssertEqual(captured.paths, ["/rest/v1/rpc/set_primary_metric", "/rest/v1/performance_metrics"])
  }

  func testUnchanged_throwsNothingChanged() async {
    for readBack in ["[{\"is_primary\":false}]", "[]"] {
      do {
        try await service(readBack: readBack).setPrimaryMetric(id: "p1")
        XCTFail("\(readBack) must not count as updated")
      } catch {
        XCTAssertTrue(error is NothingChangedError, "\(error)")
      }
    }
  }
}
