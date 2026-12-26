import Supabase
import XCTest
@testable import TheRecruitingCompass

/// Pins the real `player_profiles` request and row mapping behind `{{profileLink}}`: an unpublished
/// profile must never yield a `/p/` link, and a published one must not lose its link (ios#880).
@MainActor
final class TemplateContextServiceProfileLinkTests: XCTestCase {
  nonisolated deinit {}

  private final class Captured: @unchecked Sendable {
    var profileRequests: [URLRequest] = []
  }

  private var captured = Captured()

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func makeService(profileRow: String) -> TemplateContextService {
    captured = Captured()
    let captured = captured
    StubURLProtocol.handler = { request in
      let isProfiles = request.url?.path == "/rest/v1/player_profiles"
      if isProfiles { captured.profileRequests.append(request) }
      let response = HTTPURLResponse(
        url: request.url!, statusCode: isProfiles ? 200 : 404, httpVersion: nil,
        headerFields: ["Content-Type": "application/json"])!
      return (response, Data((isProfiles ? "[\(profileRow)]" : "[]").utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let client = SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!,
      supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config))))
    return TemplateContextService(
      supabaseManager: SupabaseManager(client: client), videoLinksService: MockVideoLinksService())
  }

  private func profileLink(row: String) async -> String? {
    let coach = Coach.mock(id: "c1", firstName: "Pat", lastName: "Coach")
    let context = await makeService(profileRow: row).buildContext(
      coach: coach, school: nil, athleteUserId: "athlete-1", authored: [:], now: Date())
    return context.derived["profileLink"]
  }

  func test_unpublishedProfile_yieldsNoProfileLink() async {
    let link = await profileLink(
      row: #"{"vanity_slug":"jordan-lee","hash_slug":"ab12cd","is_published":false}"#)
    XCTAssertNil(link)
  }

  func test_publishedProfileWithoutVanity_linksToHashSlug() async {
    let link = await profileLink(row: #"{"vanity_slug":null,"hash_slug":"ab12cd","is_published":true}"#)
    XCTAssertEqual(link, "https://myrecruitingcompass.com/p/ab12cd")
  }

  func test_publishedProfileWithVanity_linksToVanitySlug() async {
    let link = await profileLink(
      row: #"{"vanity_slug":"jordan-lee","hash_slug":"ab12cd","is_published":true}"#)
    XCTAssertEqual(link, "https://myrecruitingcompass.com/p/jordan-lee")
  }

  func test_profileRequestSelectsIsPublished() async throws {
    _ = await profileLink(row: #"{"vanity_slug":null,"hash_slug":"ab12cd","is_published":true}"#)
    let request = try XCTUnwrap(captured.profileRequests.first)
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let select = try XCTUnwrap(items.first { $0.name == "select" }?.value)
    XCTAssertTrue(select.contains("is_published"), "select was \(select)")
  }
}
