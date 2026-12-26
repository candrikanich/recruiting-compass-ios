import Supabase
import XCTest
@testable import TheRecruitingCompass

/// ios#971: the re-save after repairing a stored value goes to the account that was read, not to whoever is
/// signed in by then.
final class PreferenceRepairAccountTests: XCTestCase {
  private struct Stored: Codable { let count: Int }

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  func test_theRepairedValueIsSavedForTheAccountThatWasRead() async throws {
    nonisolated(unsafe) var writes: [String] = []
    StubURLProtocol.handler = { request in
      let isRead = request.httpMethod == "GET"
      if !isRead { writes.append(request.url?.query ?? "") }
      let body = isRead ? #"[{"data":{"count":true},"updated_at":null}]"# : "[]"
      return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
              Data(body.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let manager = SupabaseManager(client: SupabaseClient(
      supabaseURL: URL(string: "https://fake.invalid")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(
        auth: .init(storage: MemoryAuthStorage(), autoRefreshToken: false),
        global: .init(session: URLSession(configuration: config))
      )
    ))

    let stored: Stored? = try await PreferenceServiceImpl(supabaseManager: manager)
      .fetchPreferences(category: .player, userId: "user-1")

    XCTAssertEqual(stored?.count, 1)
    XCTAssertEqual(writes.count, 1)
    XCTAssertTrue(writes.first?.contains("user_id=eq.user-1") == true)
  }
}
