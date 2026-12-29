import Supabase
import XCTest
@testable import TheRecruitingCompass

/// `interaction_logged` matches web: one event per saved interaction with its type only, none on failure. Every
/// screen that saves an interaction goes through one of these three services.
@MainActor
final class InteractionLoggedAnalyticsTests: XCTestCase {
  nonisolated deinit {}
  private var harness: AnalyticsHarness!
  private var fired: [[String: Any]] {
    harness.transport.events(named: "interaction_logged").map(\.properties)
  }

  override func setUp() {
    super.setUp()
    harness = AnalyticsHarness()
  }

  override func tearDown() {
    StubURLProtocol.handler = nil
    harness.restore()
    harness = nil
    super.tearDown()
  }

  // MARK: - Fixtures

  private let interactionJSON = """
  {"id":"i1","school_id":"s1","coach_id":"c1","type":"email","direction":"outbound","subject":"Private subject",
   "content":"Private message","occurred_at":"2026-01-01T00:00:00Z","logged_by":"u1","family_unit_id":"f1",
   "created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"}
  """
  private let failureBody = #"{"code":"42501","message":"denied","details":null,"hint":null}"#

  private func stub(status: Int, body: String) -> URLSession {
    StubURLProtocol.handler = { request in
      let response = HTTPURLResponse(
        url: request.url!, statusCode: status, httpVersion: nil,
        headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(body.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return URLSession(configuration: config)
  }

  private func manager(_ session: URLSession) -> SupabaseManager {
    SupabaseManager(client: SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!, supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: session))
    ))
  }

  private func saveFromForm(status: Int, body: String) async throws {
    let request = try InteractionCreateRequest(
      schoolId: "s1", coachId: "c1", type: .email, direction: .outbound, occurredAt: .now,
      subject: "Private subject", content: "Private message", sentiment: nil, loggedBy: "u1", familyUnitId: "f1"
    )
    _ = try await InteractionsServiceImpl(supabaseManager: manager(stub(status: status, body: body)))
      .createInteraction(request)
  }

  private func saveFromEvent(status: Int) async throws {
    let request = try InteractionCreateRequest(
      schoolId: "s1", coachId: "c1", eventId: "e1", type: .camp, direction: .outbound, occurredAt: .now,
      subject: "Private subject", content: "Private notes", sentiment: nil, loggedBy: "u1", familyUnitId: "f1"
    )
    try await EventsServiceImpl(supabaseManager: manager(stub(status: status, body: status == 201 ? interactionJSON : failureBody)))
      .createInteraction(request)
  }

  private func saveFromForwardedEmail(status: Int) async throws {
    let service = InboundDraftsAPIService(
      session: stub(status: status, body: #"{"ok":true,"interactionId":"i1"}"#),
      baseURLOverride: URL(string: "https://example.com")
    )
    _ = try await service.confirmDraft(
      id: "d1", schoolId: "s1", coachId: "c1", type: .phoneCall, direction: .inbound, occurredAt: .now,
      subject: "Private subject", content: "Private message", accessToken: "tok"
    )
  }

  private func assertSentOnce(type: String, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(fired.count, 1, file: file, line: line)
    XCTAssertEqual(fired.first?["type"] as? String, type, file: file, line: line)
    XCTAssertEqual(Set(fired.first?.keys.map { $0 } ?? []), ["type", "platform"], file: file, line: line)
  }

  // MARK: - Saved

  func testInteractionForm_sendsTypeOnly() async throws {
    try await saveFromForm(status: 201, body: interactionJSON)
    assertSentOnce(type: "email")
  }

  func testEventInteraction_sendsTypeOnly() async throws {
    try await saveFromEvent(status: 201)
    assertSentOnce(type: "camp")
  }

  func testForwardedEmail_sendsWebsValueForTheType() async throws {
    try await saveFromForwardedEmail(status: 200)
    assertSentOnce(type: "phone_call")
  }

  // MARK: - Not saved, or not allowed

  func testFailedSaves_sendNothing() async {
    try? await saveFromForm(status: 403, body: failureBody)
    try? await saveFromEvent(status: 403)
    try? await saveFromForwardedEmail(status: 500)
    XCTAssertTrue(fired.isEmpty)
  }

  func testOptedOut_sendsNothing() async throws {
    Analytics.applyConsent(optOut: true)
    try await saveFromForm(status: 201, body: interactionJSON)
    try await saveFromEvent(status: 201)
    try await saveFromForwardedEmail(status: 200)
    XCTAssertTrue(fired.isEmpty)
  }
}
