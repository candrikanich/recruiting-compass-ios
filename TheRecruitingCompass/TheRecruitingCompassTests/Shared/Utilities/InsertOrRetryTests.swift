import Supabase
import XCTest
@testable import TheRecruitingCompass

/// web#2573: a save whose reply was lost is updated on the next try, never copied.
@MainActor
final class InsertOrRetryTests: XCTestCase {
  nonisolated deinit {}

  private struct Sent {
    let method: String
    let query: String
    let body: [String: Any]
  }

  private struct SavedID: Decodable, Sendable { let id: String }

  nonisolated(unsafe) private static var sent: [Sent] = []

  override func setUp() {
    super.setUp()
    Self.sent = []
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func client(insert: (Int, String), update: String = "[]") -> SupabaseClient {
    StubURLProtocol.handler = { request in
      let method = request.httpMethod ?? ""
      let body = Self.body(of: request)
      Self.sent.append(Sent(method: method, query: request.url?.query ?? "", body: body))
      let (status, json) = method == "POST" ? insert : (200, update)
      let response = HTTPURLResponse(
        url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(json.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!, supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    )
  }

  nonisolated private static func body(of request: URLRequest) -> [String: Any] {
    var data = request.httpBody ?? Data()
    if let stream = request.httpBodyStream {
      stream.open()
      defer { stream.close() }
      var buffer = [UInt8](repeating: 0, count: 4096)
      while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
        data.append(contentsOf: buffer[0..<count])
      }
    }
    return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
  }

  private func request(id: String?) throws -> InteractionCreateRequest {
    var request = try InteractionCreateRequest(
      schoolId: "s1", coachId: nil, type: .email, direction: .outbound, occurredAt: .now,
      subject: nil, content: "Second try", sentiment: nil, loggedBy: "u1", familyUnitId: "f1"
    )
    request.id = id
    return request
  }

  private let repeated = (
    409,
    #"{"code":"23505","message":"duplicate key value violates unique constraint \"interactions_pkey\""}"#
  )

  func testRepeatedID_updatesTheSavedRecord() async throws {
    let client = client(insert: repeated, update: #"[{"id":"r1"}]"#)

    let saved: SavedID = try await client.insertOrRetry(try request(id: "r1"), into: "interactions")

    XCTAssertEqual(saved.id, "r1")
    XCTAssertEqual(Self.sent.map(\.method), ["POST", "PATCH"])
    let update = try XCTUnwrap(Self.sent.last)
    for filter in ["id=eq.r1", "logged_by=eq.u1", "family_unit_id=eq.f1"] {
      XCTAssertTrue(update.query.contains(filter), "Missing \(filter)")
    }
    XCTAssertEqual(update.body["content"] as? String, "Second try")
    XCTAssertTrue(update.body["subject"] is NSNull, "A cleared field must be blanked")
    XCTAssertNil(update.body["id"])
    XCTAssertNil(update.body["logged_by"])
    XCTAssertNil(update.body["family_unit_id"])
  }

  func testRepeatedID_onSomeoneElsesRecord_fails() async throws {
    let client = client(insert: repeated)
    do {
      let _: SavedID = try await client.insertOrRetry(try request(id: "r1"), into: "interactions")
      XCTFail("Expected a failure")
    } catch {
      XCTAssertTrue(error is RetryRefusedError, "Got \(error)")
    }
  }

  func testOtherFailures_areNotRetried() async throws {
    let client = client(insert: (403, #"{"code":"42501","message":"denied"}"#))
    do {
      let _: SavedID = try await client.insertOrRetry(try request(id: "r1"), into: "interactions")
      XCTFail("Expected a failure")
    } catch {
      XCTAssertEqual((error as? PostgrestError)?.code, "42501")
    }
    XCTAssertEqual(Self.sent.map(\.method), ["POST"])
  }

  func testNoID_isLeftToTheDatabase() async throws {
    let client = client(insert: (201, #"{"id":"generated"}"#))

    let saved: SavedID = try await client.insertOrRetry(try request(id: nil), into: "interactions")

    XCTAssertEqual(saved.id, "generated")
    XCTAssertFalse(try XCTUnwrap(Self.sent.first).body.keys.contains("id"))
  }
}
