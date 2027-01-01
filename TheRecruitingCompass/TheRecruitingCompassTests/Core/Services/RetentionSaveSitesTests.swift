import Supabase
import XCTest
@testable import TheRecruitingCompass

private typealias User = TheRecruitingCompass.User

/// Every service call that saves a school, coach, interaction or event counts it for `second_action_kind`, for
/// the account that started it. Each test drives the real service against a stubbed server.
@MainActor
final class RetentionSaveSitesTests: XCTestCase {
  nonisolated deinit {}

  private var harness: AnalyticsHarness!
  private var originalShared: RetentionAnalytics!
  private let account = AccountBox()

  override func setUp() async throws {
    harness = AnalyticsHarness()
    originalShared = RetentionAnalytics.shared
    account.signIn("u1")
    let account = account
    RetentionAnalytics.shared = RetentionAnalytics(
      account: { account.user },
      readAccount: { _ in
        account.reads += 1
        if account.readHangs { try await Task.sleep(for: .seconds(60)) }
        return .init(analyticsOptOut: false, createdAt: AccountBox.createdAt)
      })
  }

  override func tearDown() async throws {
    StubURLProtocol.handler = nil
    RetentionAnalytics.shared = originalShared
    harness.restore()
    harness = nil
  }

  // MARK: - Save paths

  private struct Site {
    let name: String
    let kind: String
    let body: String
    let save: (URLSession) async throws -> Void
  }

  private static let stamps = #""created_at":"2027-01-02T00:00:00Z","updated_at":"2027-01-02T00:00:00Z""#

  private nonisolated static func manager(_ session: URLSession) -> SupabaseManager {
    SupabaseManager(client: SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!, supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: session))))
  }

  private nonisolated static func coachRequest() throws -> CoachCreateRequest {
    try CoachCreateRequest(
      schoolId: "s1", userId: "u1", familyUnitId: "f1", role: "head", firstName: "Pat", lastName: "Lee")
  }

  private nonisolated static func interactionRequest() throws -> InteractionCreateRequest {
    try InteractionCreateRequest(
      schoolId: "s1", coachId: "c1", type: .email, direction: .outbound, occurredAt: .now,
      subject: nil, content: nil, sentiment: nil, loggedBy: "u1", familyUnitId: "f1")
  }

  private var sites: [Site] {
    let school = """
    {"id":"s1","user_id":"u1","name":"State U","status":"researching","family_unit_id":"f1",\(Self.stamps)}
    """
    let coach = """
    {"id":"c1","first_name":"Pat","last_name":"Lee","school_id":"s1","tags":[],"responsiveness_score":0,\(Self.stamps)}
    """
    let interaction = """
    {"id":"i1","school_id":"s1","type":"email","direction":"outbound","occurred_at":"2027-01-02T00:00:00Z",
     "logged_by":"u1","family_unit_id":"f1",\(Self.stamps)}
    """
    let event = """
    {"id":"e1","user_id":"u1","name":"Summer Camp","type":"camp","start_date":"2027-06-01","registered":false,
     "attended":false,\(Self.stamps)}
    """
    return [
      Site(name: "SchoolsRepository.createSchool", kind: "school", body: school) { session in
        _ = try await SchoolsRepositoryImpl(supabaseManager: Self.manager(session)).createSchool(
          request: SchoolCreateRequest(
            userId: "u1", familyUnitId: "f1", name: "State U", location: nil, city: nil, state: nil,
            division: "D1", conference: nil, website: nil, twitterHandle: nil, instagramHandle: nil,
            ncaaId: nil, notes: nil, status: "researching", academicInfo: nil, faviconUrl: nil))
      },
      Site(name: "EventsService.createSchool", kind: "school", body: #"{"id":"s1","name":"State U"}"#) { session in
        _ = try await EventsServiceImpl(supabaseManager: Self.manager(session))
          .createSchool(name: "State U", location: nil, userId: "u1", familyUnitId: "f1")
      },
      Site(name: "CoachesService.createCoach", kind: "coach", body: coach) { session in
        _ = try await CoachesServiceImpl(supabaseManager: Self.manager(session))
          .createCoach(request: Self.coachRequest())
      },
      Site(name: "InteractionsService.createCoach", kind: "coach", body: coach) { session in
        _ = try await InteractionsServiceImpl(supabaseManager: Self.manager(session))
          .createCoach(Self.coachRequest())
      },
      Site(name: "InteractionsService.createInteraction", kind: "interaction", body: interaction) { session in
        _ = try await InteractionsServiceImpl(supabaseManager: Self.manager(session))
          .createInteraction(Self.interactionRequest())
      },
      Site(name: "EventsService.createInteraction", kind: "interaction", body: interaction) { session in
        try await EventsServiceImpl(supabaseManager: Self.manager(session))
          .createInteraction(Self.interactionRequest())
      },
      Site(name: "InboundDraftsAPIService.confirmDraft", kind: "interaction",
           body: #"{"ok":true,"interactionId":"i1"}"#) { session in
        _ = try await InboundDraftsAPIService(session: session, baseURLOverride: URL(string: "https://example.com"))
          .confirmDraft(
            id: "d1", schoolId: "s1", coachId: "c1", type: .email, direction: .inbound, occurredAt: .now,
            subject: nil, content: nil, accessToken: "tok")
      },
      Site(name: "EventsService.createEvent", kind: "event", body: event) { session in
        _ = try await EventsServiceImpl(supabaseManager: Self.manager(session)).createEvent(
          CreateEventRequest(
            type: "camp", name: "Summer Camp", startDate: "2027-06-01", endDate: nil, startTime: nil, endTime: nil,
            checkinTime: nil, schoolId: nil, location: nil, address: nil, city: nil, state: nil, url: nil,
            description: nil, eventSource: nil, cost: nil, registered: false, attended: false, performanceNotes: nil,
            userId: "u1", familyUnitId: "f1"))
      }
    ]
  }

  private func session(status: Int, body: String, during: @escaping () -> Void = {}) -> URLSession {
    StubURLProtocol.handler = { request in
      during()
      let response = HTTPURLResponse(
        url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
      let failure = #"{"code":"42501","message":"denied","details":null,"hint":null}"#
      return (response, Data((status < 300 ? body : failure).utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return URLSession(configuration: config)
  }

  private var remembered: String? { Analytics.defaults.string(forKey: "analytics.secondActionKind.u1") }

  private func forget() { Analytics.defaults.removeObject(forKey: "analytics.secondActionKind.u1") }

  // MARK: - Tests

  func testEverySavePath_remembersItsKind() async throws {
    for site in sites {
      forget()
      try await site.save(session(status: 200, body: site.body))
      XCTAssertEqual(remembered, site.kind, site.name)
    }
  }

  func testEverySavePath_asTheSecondKind_sendsTheEvent() async throws {
    for site in sites {
      let before = harness.transport.events(named: "second_action_kind").count
      let first = site.kind == "school" ? "coach" : "school"
      Analytics.defaults.set(first, forKey: "analytics.secondActionKind.u1")
      try await site.save(session(status: 200, body: site.body))
      for _ in 0..<200 where remembered != "sent" { try await Task.sleep(for: .milliseconds(5)) }
      XCTAssertEqual(harness.transport.events(named: "second_action_kind").count - before, 1, site.name)
    }
  }

  func testFailedSave_countsNothing() async {
    for site in sites {
      forget()
      try? await site.save(session(status: 403, body: site.body))
      XCTAssertNil(remembered, site.name)
    }
  }

  func testAccountSwitchDuringSave_countsForNobody() async throws {
    for site in sites {
      forget()
      Analytics.defaults.removeObject(forKey: "analytics.secondActionKind.u2")
      account.signIn("u1")
      let account = account
      try await site.save(session(status: 200, body: site.body, during: { account.signIn("u2") }))
      XCTAssertNil(remembered, site.name)
      XCTAssertNil(Analytics.defaults.string(forKey: "analytics.secondActionKind.u2"), site.name)
    }
  }

  func testSignInDuringSave_countsForNobody() async throws {
    for site in sites {
      forget()
      account.signOut()
      let account = account
      try await site.save(session(status: 200, body: site.body, during: { account.signIn("u1") }))
      XCTAssertNil(remembered, site.name)
    }
  }

  func testSave_doesNotWaitForTheRead() async throws {
    account.readHangs = true
    for site in sites {
      let first = site.kind == "school" ? "coach" : "school"
      Analytics.defaults.set(first, forKey: "analytics.secondActionKind.u1")
      RetentionAnalytics.shared = RetentionAnalytics(
        account: { [account] in account.user },
        readAccount: { _ in
          try await Task.sleep(for: .seconds(60))
          return nil
        })
      let started = Date()
      try await site.save(session(status: 200, body: site.body))
      XCTAssertLessThan(Date().timeIntervalSince(started), 10, site.name)
    }
  }
}

/// Read and changed from the stubbed server's thread.
private final class AccountBox: @unchecked Sendable {
  static let createdAt = "2027-01-02T00:00:00Z"
  private let lock = NSLock()
  private var current: User?
  var reads = 0
  var readHangs = false

  var user: User? { lock.withLock { current } }

  func signIn(_ id: String) {
    let user = User(
      id: id, email: "sample@example.com", emailConfirmedAt: nil, createdAt: Self.createdAt,
      updatedAt: Self.createdAt, role: .player, analyticsOptOut: false)
    lock.withLock { current = user }
  }

  func signOut() { lock.withLock { current = nil } }
}
