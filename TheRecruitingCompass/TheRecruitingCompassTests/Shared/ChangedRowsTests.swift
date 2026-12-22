import Supabase
import XCTest
@testable import TheRecruitingCompass

/// Pins the real services against PostgREST's answer to a write refused by an access rule: HTTP 200 and no rows.
final class ChangedRowsTests: XCTestCase {
  nonisolated deinit {}

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func manager(answering body: String) -> SupabaseManager {
    StubURLProtocol.handler = { request in
      let response = HTTPURLResponse(
        url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(body.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return SupabaseManager(client: SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    ))
  }

  private func writes(_ manager: SupabaseManager) -> [(name: String, run: () async throws -> Void)] {
    [
      ("school", { try await SchoolsRepositoryImpl(supabaseManager: manager).deleteSchool(id: "1") }),
      ("favorite", {
        try await SchoolsRepositoryImpl(supabaseManager: manager).toggleFavorite(id: "1", isFavorite: true)
      }),
      ("coach", { try await CoachesServiceImpl(supabaseManager: manager).deleteCoach(id: "1") }),
      ("event", { try await EventsServiceImpl(supabaseManager: manager).deleteEvent(id: "1") }),
      ("event metric", { try await EventsServiceImpl(supabaseManager: manager).deleteMetric(id: "1") }),
      ("interaction", { try await InteractionsServiceImpl(supabaseManager: manager).deleteInteraction(id: "1") }),
      ("offer", { try await OffersServiceImpl(supabaseManager: manager).deleteOffer(id: "1") }),
      ("metric", { try await PerformanceServiceImpl(supabaseManager: manager).deleteMetric(id: "1") }),
      ("deadline", { try await DeadlinesServiceImpl(supabaseManager: manager).deleteDeadline(id: "1", familyUnitId: "f") }),
      ("video", { try await VideoLinksServiceImpl(supabaseManager: manager).deleteVideoLink(id: "1", userId: "u") }),
      ("template", { try await CommunicationTemplatesServiceImpl(supabaseManager: manager).deleteTemplate(id: "1") })
    ]
  }

  func testARefusedWriteThrows() async {
    for write in writes(manager(answering: "[]")) {
      do {
        try await write.run()
        XCTFail("\(write.name): a write that changed nothing must not look like it worked")
      } catch {
        XCTAssertTrue(error is NothingChangedError, "\(write.name): \(error)")
        XCTAssertFalse(isForeignKeyViolation(error), "\(write.name): must not fall through to a cascade delete")
      }
    }
  }

  func testAWriteThatChangedARowSucceeds() async throws {
    for write in writes(manager(answering: #"[{"id": "1"}]"#)) {
      try await write.run()
    }
  }

  /// Storage allows a read-only family to delete the file, so the plan has to be checked before it is touched.
  func testARefusedDocumentDeleteNeverTouchesTheFile() async {
    let paths = PathLog()
    StubURLProtocol.handler = { request in
      let path = request.url!.path
      paths.append(path)
      let body = path.hasSuffix("family_can_write") ? "false" : """
      {"id": "d", "user_id": "u", "family_unit_id": "fam-A", "type": "transcript", "title": "T",
       "version": 1, "is_current": true, "shared_with_schools": [],
       "file_url": "u/file.pdf", "created_at": "2026-12-07T21:00:00+00:00"}
      """
      let response = HTTPURLResponse(
        url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(body.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let service = DocumentsServiceImpl(client: SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    ))
    do {
      try await service.deleteDocument(id: "d", userId: "u")
      XCTFail("a refused delete must throw")
    } catch {
      XCTAssertTrue(error is NothingChangedError, "\(error)")
    }
    XCTAssertEqual(paths.all, ["/rest/v1/documents", "/rest/v1/rpc/family_can_write"])
  }
}

private final class PathLog: @unchecked Sendable {
  private let lock = NSLock()
  private var stored: [String] = []
  var all: [String] { lock.withLock { stored } }
  func append(_ path: String) { lock.withLock { stored.append(path) } }
}
