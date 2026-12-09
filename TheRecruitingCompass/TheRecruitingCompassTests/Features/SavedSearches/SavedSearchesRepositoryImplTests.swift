import Supabase
import XCTest
@testable import TheRecruitingCompass

/// Pins the real queries (not the mock): prod RLS lets a multi-family user read every one of their families'
/// rows, so these client-side filters and the insert payload are what enforce "active family only".
final class SavedSearchesRepositoryImplTests: XCTestCase {
  nonisolated deinit {}

  private final class Captured: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [URLRequest] = []
    var requests: [URLRequest] { lock.withLock { stored } }
    func append(_ request: URLRequest) { lock.withLock { stored.append(request) } }
  }

  private var captured = Captured()
  private let active = SavedSearchScope(userId: "user-1", familyUnitId: "family-A")

  override func setUp() {
    super.setUp()
    captured = Captured()
    respond(status: 200, body: "[]")
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func respond(status: Int, body: String) {
    let captured = captured
    StubURLProtocol.handler = { request in
      captured.append(request)
      let response = HTTPURLResponse(
        url: request.url!, statusCode: status, httpVersion: nil,
        headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(body.utf8))
    }
  }

  private func makeRepository(scope: SavedSearchScope?) -> SavedSearchesRepositoryImpl {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let client = SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    )
    return SavedSearchesRepositoryImpl(client: client, scope: { scope })
  }

  private func query(_ request: URLRequest) -> [String: String] {
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
  }

  private func body(_ request: URLRequest) throws -> [String: Any] {
    var data = request.httpBody
    if data == nil, let stream = request.httpBodyStream {
      stream.open()
      defer { stream.close() }
      var bytes = Data()
      var buffer = [UInt8](repeating: 0, count: 4096)
      while stream.hasBytesAvailable {
        let count = stream.read(&buffer, maxLength: buffer.count)
        if count <= 0 { break }
        bytes.append(buffer, count: count)
      }
      data = bytes
    }
    let object = try JSONSerialization.jsonObject(with: try XCTUnwrap(data))
    if let array = object as? [[String: Any]] { return try XCTUnwrap(array.first) }
    return try XCTUnwrap(object as? [String: Any])
  }

  private func rowJSON(
    id: String = "s-1", familyUnitId: String = "family-A", searchType: String = "schools", isFavorite: Bool = false
  ) -> String {
    """
    {"id": "\(id)", "user_id": "user-1", "family_unit_id": "\(familyUnitId)", "name": "Ohio", "description": null,
     "query": "ohio", "search_type": "\(searchType)", "filters": {"v": 1}, "is_favorite": \(isFavorite),
     "use_count": 1, "last_used_at": null, "created_at": "2026-12-07T21:00:00+00:00",
     "updated_at": "2026-12-07T21:00:00+00:00"}
    """
  }

  // MARK: - Family scoping

  func testListFiltersByUserAndActiveFamily() async throws {
    _ = try await makeRepository(scope: active).list()

    let request = try XCTUnwrap(captured.requests.first)
    let params = query(request)
    XCTAssertEqual(request.httpMethod, "GET")
    XCTAssertEqual(request.url?.path, "/rest/v1/saved_searches")
    XCTAssertEqual(params["user_id"], "eq.user-1")
    XCTAssertEqual(params["family_unit_id"], "eq.family-A")
    XCTAssertEqual(params["order"], "updated_at.desc.nullslast")
  }

  func testCreateAlwaysCarriesTheActiveFamilyAndUser() async throws {
    respond(status: 201, body: rowJSON())
    let draft = SavedSearchDraft(
      name: " Ohio D1 ", description: "  ", query: "ohio", searchType: .schools,
      filters: SavedSearchFilters(schools: .init(division: "D1"))
    )

    _ = try await makeRepository(scope: active).create(draft)

    let request = try XCTUnwrap(captured.requests.first)
    let payload = try body(request)
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertEqual(payload["family_unit_id"] as? String, "family-A")
    XCTAssertEqual(payload["user_id"] as? String, "user-1")
    XCTAssertEqual(payload["name"] as? String, "Ohio D1")
    XCTAssertEqual(payload["query"] as? String, "ohio")
    XCTAssertEqual(payload["search_type"] as? String, "schools")
    XCTAssertNil(payload["description"] as? String)
    XCTAssertEqual((payload["filters"] as? [String: Any])?["v"] as? Int, 1)
  }

  func testCreateFollowsTheFamilyThatIsActiveAtCallTime() async throws {
    respond(status: 201, body: rowJSON())
    nonisolated(unsafe) var current = active
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let client = SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!, supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    )
    let repository = SavedSearchesRepositoryImpl(client: client, scope: { current })

    _ = try await repository.create(SavedSearchDraft(name: "One"))
    current = SavedSearchScope(userId: "user-1", familyUnitId: "family-B")
    _ = try await repository.create(SavedSearchDraft(name: "Two"))

    let families = try captured.requests.map { try body($0)["family_unit_id"] as? String }
    XCTAssertEqual(families, ["family-A", "family-B"])
  }

  func testDeleteIsLimitedToTheRowUserAndActiveFamily() async throws {
    try await makeRepository(scope: active).delete(id: "s-1")

    let request = try XCTUnwrap(captured.requests.first)
    let params = query(request)
    XCTAssertEqual(request.httpMethod, "DELETE")
    XCTAssertEqual(params["id"], "eq.s-1")
    XCTAssertEqual(params["user_id"], "eq.user-1")
    XCTAssertEqual(params["family_unit_id"], "eq.family-A")
  }

  func testFavoriteToggleIsLimitedToTheRowUserAndActiveFamily() async throws {
    respond(status: 200, body: "[\(rowJSON(isFavorite: true))]")

    let updated = try await makeRepository(scope: active).setFavorite(id: "s-1", isFavorite: true)

    let request = try XCTUnwrap(captured.requests.first)
    let params = query(request)
    XCTAssertEqual(request.httpMethod, "PATCH")
    XCTAssertEqual(params["id"], "eq.s-1")
    XCTAssertEqual(params["user_id"], "eq.user-1")
    XCTAssertEqual(params["family_unit_id"], "eq.family-A")
    XCTAssertEqual(try body(request)["is_favorite"] as? Bool, true)
    XCTAssertTrue(updated.isFavorite)
  }

  func testNoActiveFamilyThrowsAndSendsNothing() async throws {
    let repository = makeRepository(scope: nil)

    await assertThrows(.noActiveFamily) { _ = try await repository.list() }
    await assertThrows(.noActiveFamily) { _ = try await repository.create(SavedSearchDraft(name: "x")) }
    await assertThrows(.noActiveFamily) { try await repository.delete(id: "s-1") }
    await assertThrows(.noActiveFamily) { _ = try await repository.setFavorite(id: "s-1", isFavorite: true) }
    await assertThrows(.noActiveFamily) { _ = try await repository.recordUse(id: "s-1") }
    XCTAssertTrue(captured.requests.isEmpty)
  }

  // MARK: - Use count RPC

  func testRecordUseCallsTheAtomicRpc() async throws {
    respond(status: 200, body: "[\(rowJSON())]")

    let updated = try await makeRepository(scope: active).recordUse(id: "s-1")

    XCTAssertEqual(captured.requests.count, 1, "the bump must be one atomic RPC, not a read-modify-write")
    let request = try XCTUnwrap(captured.requests.first)
    XCTAssertEqual(request.httpMethod, "POST")
    XCTAssertNotEqual(request.httpMethod, "PATCH")
    XCTAssertEqual(request.url?.path, "/rest/v1/rpc/record_saved_search_use")
    XCTAssertEqual(try body(request)["p_id"] as? String, "s-1")
    XCTAssertEqual(updated.id, "s-1")
  }

  // MARK: - Lists survive odd rows

  func testListSkipsAnUnreadableRowAndKeepsTheRest() async throws {
    let broken = #"{"id": "bad", "name": "no owner"}"#
    respond(status: 200, body: "[\(rowJSON(id: "s-1")), \(broken), \(rowJSON(id: "s-3", searchType: "metrics"))]")

    let searches = try await makeRepository(scope: active).list()

    XCTAssertEqual(searches.map(\.id), ["s-1", "s-3"])
    XCTAssertEqual(searches.visibleOnIOS.map(\.id), ["s-1"])
  }

  // MARK: - Errors surface as user-facing copy

  func testListFailureIsLoadFailedWithoutRawText() async throws {
    respond(status: 500, body: #"{"message": "connection to server at 10.0.0.5 failed"}"#)
    let repository = makeRepository(scope: active)

    let error = await captureError { _ = try await repository.list() }

    XCTAssertEqual(error, .loadFailed)
    XCTAssertEqual(error?.userMessage, "Couldn't load your saved searches. Try again in a moment.")
    XCTAssertFalse(error?.errorDescription?.contains("10.0.0.5") ?? true)
  }

  func testCreateFailureIsSaveFailed() async throws {
    respond(status: 500, body: #"{"message": "boom"}"#)
    let repository = makeRepository(scope: active)

    let error = await captureError { _ = try await repository.create(SavedSearchDraft(name: "x")) }

    XCTAssertEqual(error, .saveFailed)
    XCTAssertEqual(error?.userMessage, "Couldn't save that search. Try again in a moment.")
  }

  func testCreateAgainstAReadOnlyFamilyIsReadOnly() async throws {
    respond(status: 403, body: #"{"code": "42501", "message": "new row violates row-level security policy"}"#)
    let repository = makeRepository(scope: active)

    let error = await captureError { _ = try await repository.create(SavedSearchDraft(name: "x")) }

    XCTAssertEqual(error, .readOnly)
    XCTAssertEqual(error?.userMessage, "That change wasn't saved because this family is read-only right now.")
  }

  func testUpdateThatChangesNoRowIsReadOnly() async throws {
    respond(status: 200, body: "[]")
    let repository = makeRepository(scope: active)

    let favorite = await captureError { _ = try await repository.setFavorite(id: "s-1", isFavorite: true) }
    let use = await captureError { _ = try await repository.recordUse(id: "s-1") }

    XCTAssertEqual(favorite, .readOnly)
    XCTAssertEqual(use, .readOnly)
  }

  func testDeleteFailureIsDeleteFailed() async throws {
    respond(status: 500, body: #"{"message": "boom"}"#)
    let repository = makeRepository(scope: active)

    let error = await captureError { try await repository.delete(id: "s-1") }

    XCTAssertEqual(error, .deleteFailed)
  }

  func testBlankNameIsRejectedBeforeAnyRequest() async throws {
    let repository = makeRepository(scope: active)

    let error = await captureError { _ = try await repository.create(SavedSearchDraft(name: "  \n")) }

    XCTAssertEqual(error, .blankName)
    XCTAssertEqual(error?.userMessage, "Give this search a name.")
    XCTAssertTrue(captured.requests.isEmpty)
  }

  func testEveryErrorHasUserFacingCopy() {
    let all: [SavedSearchesError] = [
      .noActiveFamily, .blankName, .readOnly, .loadFailed, .saveFailed, .deleteFailed, .updateFailed
    ]
    for error in all {
      XCTAssertFalse(error.userMessage.isEmpty)
      XCTAssertEqual(error.errorDescription, error.userMessage)
    }
  }

  // MARK: - Helpers

  private func captureError(_ work: () async throws -> Void) async -> SavedSearchesError? {
    do {
      try await work()
      return nil
    } catch {
      return error as? SavedSearchesError
    }
  }

  private func assertThrows(
    _ expected: SavedSearchesError, file: StaticString = #filePath, line: UInt = #line,
    _ work: () async throws -> Void
  ) async {
    let error = await captureError(work)
    XCTAssertEqual(error, expected, file: file, line: line)
  }
}
