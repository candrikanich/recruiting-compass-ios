import Supabase
import SwiftUI
import UIKit
import XCTest
@testable import TheRecruitingCompass

private typealias User = TheRecruitingCompass.User

/// `returned_within_7_days` and `second_action_kind`, per docs/analytics-events.md in the web repo.
@MainActor
final class RetentionAnalyticsTests: XCTestCase {
  nonisolated deinit {}

  private var harness: AnalyticsHarness!
  private var transport: RecordingTransport { harness.transport }
  private var account: User?
  private var server: RetentionAnalytics.ServerAccount?
  private var readFails = false
  private var reads: [String] = []
  /// Runs while the read is in flight.
  private var duringRead: (() -> Void)?
  private var held: [CheckedContinuation<Void, Never>] = []
  private var holdsReads = false
  private var now = Date(timeIntervalSince1970: 0)
  private var zone = TimeZone(identifier: "America/New_York")!

  override func setUp() async throws {
    harness = AnalyticsHarness()
    signUp("2027-03-01T15:00:00.123456+00:00")
    now = date("2027-03-02T15:00:00Z")
  }

  override func tearDown() async throws {
    releaseReads()
    harness.restore()
    harness = nil
  }

  // MARK: - Fixtures

  private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

  private func user(
    _ id: String = "u1", createdAt: String, optOut: Bool? = false, role: UserRole? = .player
  ) -> User {
    User(
      id: id, email: "sample@example.com", emailConfirmedAt: nil, createdAt: createdAt, updatedAt: createdAt,
      role: role, analyticsOptOut: optOut
    )
  }

  private func signUp(_ createdAt: String, id: String = "u1", optOut: Bool? = false, role: UserRole? = .player) {
    account = user(id, createdAt: createdAt, optOut: optOut, role: role)
    server = .init(analyticsOptOut: false, createdAt: createdAt)
  }

  private func makeSubject() -> RetentionAnalytics {
    RetentionAnalytics(
      account: { self.account },
      readAccount: { id in
        self.reads.append(id)
        if self.holdsReads { await withCheckedContinuation { self.held.append($0) } }
        self.duringRead?()
        if self.readFails { throw URLError(.notConnectedToInternet) }
        return self.server
      },
      now: { self.now },
      timeZone: { self.zone }
    )
  }

  private func releaseReads() {
    holdsReads = false
    let waiting = held
    held = []
    waiting.forEach { $0.resume() }
  }

  private func waitForHeldRead() async {
    for _ in 0..<1000 where held.isEmpty { await Task.yield() }
    XCTAssertFalse(held.isEmpty, "no read started")
  }

  private func visit(_ subject: RetentionAnalytics? = nil) async {
    await (subject ?? makeSubject()).recordReturnVisit()?.value
  }

  private func save(_ kinds: RetentionAnalytics.ActionKind..., by actor: String? = "u1") async {
    let subject = makeSubject()
    for kind in kinds { await subject.recordAction(kind, by: actor)?.value }
  }

  private var returns: [RecordingTransport.Event] { transport.events(named: "returned_within_7_days") }
  private var seconds: [RecordingTransport.Event] { transport.events(named: "second_action_kind") }

  // MARK: - Day edges

  private func sendsOnVisit(created: String, visit visitAt: String, zone zoneName: String = "America/New_York")
    async -> Bool {
    Analytics.defaults.removeObject(forKey: "analytics.returnedWithin7DaysSent.u1")
    let before = returns.count
    zone = TimeZone(identifier: zoneName)!
    signUp(created)
    now = date(visitAt)
    await visit()
    return returns.count > before
  }

  func testDays_areCalendarDaysInTheDevicesTimeZone() async {
    // Signed up 2027-01-10 23:59 in New York.
    let lateSignup = "2027-01-11T04:59:00Z"
    var sent = await sendsOnVisit(created: lateSignup, visit: "2027-01-11T04:59:59Z")
    XCTAssertFalse(sent, "signup day")
    sent = await sendsOnVisit(created: lateSignup, visit: "2027-01-11T05:00:00Z")
    XCTAssertTrue(sent, "just after midnight")
    sent = await sendsOnVisit(created: lateSignup, visit: "2027-01-18T04:59:00Z")
    XCTAssertTrue(sent, "last minute of day 7")
    sent = await sendsOnVisit(created: lateSignup, visit: "2027-01-18T05:00:00Z")
    XCTAssertFalse(sent, "day 8")
    sent = await sendsOnVisit(created: lateSignup, visit: "2027-01-09T15:00:00Z")
    XCTAssertFalse(sent, "a clock set before signup")
  }

  func testDays_daylightSavingChangeDoesNotMoveAnEdge() async {
    // Clocks jump on 2027-03-14 in New York; signup 03-13 23:30 EST.
    let signup = "2027-03-14T04:30:00Z"
    var sent = await sendsOnVisit(created: signup, visit: "2027-03-14T05:00:00Z")
    XCTAssertTrue(sent, "midnight before the jump")
    sent = await sendsOnVisit(created: signup, visit: "2027-03-21T03:59:00Z")
    XCTAssertTrue(sent, "03-20 23:59 EDT, day 7")
    sent = await sendsOnVisit(created: signup, visit: "2027-03-21T04:00:00Z")
    XCTAssertFalse(sent, "03-21 00:00 EDT, day 8")
    // Chile skips midnight itself on 2027-09-05, so that day has no 00:00.
    sent = await sendsOnVisit(
      created: "2027-09-04T16:00:00Z", visit: "2027-09-05T04:00:00Z", zone: "America/Santiago")
    XCTAssertTrue(sent, "day 1 when the day starts at 01:00")
    sent = await sendsOnVisit(
      created: "2027-09-05T15:00:00Z", visit: "2027-09-06T03:30:00Z", zone: "America/Santiago")
    XCTAssertTrue(sent, "day 1 after a day that was 23 hours long")
  }

  func testDays_bothDatesUseTheCurrentTimeZone() async {
    let signup = "2027-01-11T04:59:00Z"
    let visitAt = "2027-01-11T05:00:00Z"
    var sent = await sendsOnVisit(created: signup, visit: visitAt, zone: "America/New_York")
    XCTAssertTrue(sent, "two different days in New York")
    sent = await sendsOnVisit(created: signup, visit: visitAt, zone: "Europe/London")
    XCTAssertFalse(sent, "the same day in London")
  }

  func testUnreadableSignupDate_sendsNothing() async {
    signUp("not a date")
    await visit()
    await save(.school, .coach)
    XCTAssertTrue(transport.events.isEmpty)
    XCTAssertTrue(reads.isEmpty)
  }

  // MARK: - What is sent

  func testReturnVisit_identifiesThenCapturesWithRoleOnly() async {
    await visit()

    XCTAssertEqual(returns.count, 1)
    XCTAssertEqual(Set(returns.first?.properties.keys.map { $0 } ?? []), ["role", "platform"])
    XCTAssertEqual(returns.first?.properties["role"] as? String, "player")
    XCTAssertEqual(transport.identifies.map(\.userId), ["u1"])
    XCTAssertEqual(transport.order, ["identify", "returned_within_7_days"])
    XCTAssertEqual(reads, ["u1"])
  }

  func testSecondKind_identifiesThenCapturesWithRoleOnly() async {
    signUp("2027-03-01T15:00:00Z", role: .parent)
    await save(.school, .coach)

    XCTAssertEqual(seconds.count, 1)
    XCTAssertEqual(Set(seconds.first?.properties.keys.map { $0 } ?? []), ["role", "platform"])
    XCTAssertEqual(seconds.first?.properties["role"] as? String, "parent")
    XCTAssertEqual(transport.order, ["identify", "second_action_kind"])
  }

  func testUnknownRole_isOmitted() async {
    signUp("2027-03-01T15:00:00Z", role: nil)
    await visit()
    XCTAssertEqual(Set(returns.first?.properties.keys.map { $0 } ?? []), ["platform"])
  }

  // MARK: - Once per person per install

  func testReturnVisit_isSentOnce_andReadsNothingAfterwards() async {
    await visit()
    await visit()

    XCTAssertEqual(returns.count, 1)
    XCTAssertEqual(reads.count, 1)
  }

  func testMarks_areKeptPerPerson() async {
    await visit()
    await save(.school, .coach)
    signUp("2027-03-01T15:00:00Z", id: "u2")
    await visit()
    await save(.school, .coach, by: "u2")

    XCTAssertEqual(returns.count, 2)
    XCTAssertEqual(seconds.count, 2)
  }

  func testSameKindTwice_sendsNothing() async {
    await save(.school, .school)
    XCTAssertTrue(seconds.isEmpty)
    XCTAssertTrue(reads.isEmpty)
  }

  func testEveryPairOfDifferentKinds_sendsOnce() async {
    let kinds: [RetentionAnalytics.ActionKind] = [.school, .coach, .interaction, .event]
    for first in kinds {
      for second in kinds where second != first {
        Analytics.defaults.removeObject(forKey: "analytics.secondActionKind.u1")
        let before = seconds.count
        await save(first, second, first, second)
        XCTAssertEqual(seconds.count - before, 1, "\(first) then \(second)")
      }
    }
  }

  // MARK: - Which accounts

  func testSecondKind_countsAccountsFromTheCutoffOnly() async {
    signUp("2026-12-31T23:59:59Z")
    await save(.school, .coach)
    XCTAssertTrue(seconds.isEmpty)
    XCTAssertNil(Analytics.defaults.string(forKey: "analytics.secondActionKind.u1"))

    signUp("2027-01-01T00:00:00Z")
    await save(.school, .coach)
    XCTAssertEqual(seconds.count, 1)
  }

  /// A profile read that fell back to sign-in metadata dates the account "now".
  func testServerSignupDate_decidesForSecondKind() async {
    signUp("2027-03-01T15:00:00Z")
    server = .init(analyticsOptOut: false, createdAt: "2026-05-01T00:00:00Z")
    await save(.school, .coach)
    XCTAssertTrue(seconds.isEmpty)
    XCTAssertEqual(reads.count, 1)
  }

  func testServerSignupDate_decidesForReturnVisit() async {
    server = .init(analyticsOptOut: false, createdAt: "2026-05-01T00:00:00Z")
    await visit()
    XCTAssertTrue(returns.isEmpty)
    XCTAssertNil(Analytics.defaults.object(forKey: "analytics.returnedWithin7DaysSent.u1"))
  }

  /// The visit happened on day 7 even if the read answers after midnight.
  func testVisitOnDay7_isSentWhenTheReadAnswersTheNextDay() async {
    now = date("2027-03-09T04:59:00Z")
    duringRead = { self.now = self.date("2027-03-09T05:01:00Z") }
    await visit()
    XCTAssertEqual(returns.count, 1)
  }

  // MARK: - Consent

  private func assertNothingStoredOrSent(_ label: String) async {
    await visit()
    await save(.school, .coach)
    XCTAssertTrue(transport.events.isEmpty, label)
    XCTAssertTrue(transport.identifies.isEmpty, label)
    XCTAssertTrue(reads.isEmpty, label)
    XCTAssertNil(Analytics.defaults.object(forKey: "analytics.returnedWithin7DaysSent.u1"), label)
    XCTAssertNil(Analytics.defaults.string(forKey: "analytics.secondActionKind.u1"), label)
  }

  func testOptedOutAccount_storesAndSendsNothing() async {
    account = user(createdAt: "2027-03-01T15:00:00Z", optOut: true)
    await assertNothingStoredOrSent("opted out")
  }

  func testUnknownSetting_storesAndSendsNothing() async {
    account = user(createdAt: "2027-03-01T15:00:00Z", optOut: nil)
    await assertNothingStoredOrSent("unknown")
  }

  func testOptOutOnThisDevice_storesAndSendsNothing() async {
    Analytics.applyConsent(optOut: true)
    await assertNothingStoredOrSent("device opt-out")
  }

  func testSignedOut_storesAndSendsNothing() async {
    account = nil
    await assertNothingStoredOrSent("signed out")
  }

  func testFirstKindSavedWhileOptedOut_isNotRemembered() async {
    account = user(createdAt: "2027-03-01T15:00:00Z", optOut: true)
    await save(.school)
    account = user(createdAt: "2027-03-01T15:00:00Z", optOut: false)
    await save(.coach)
    XCTAssertTrue(seconds.isEmpty)
  }

  // MARK: - The read before sending

  /// Each refusal leaves the once-only mark unused, so the next visit or save still counts.
  private func assertRefusedThenRetried(_ label: String, refuse: () -> Void, allow: () -> Void) async {
    for key in ["analytics.returnedWithin7DaysSent.u1", "analytics.secondActionKind.u1"] {
      Analytics.defaults.removeObject(forKey: key)
    }
    let returnsBefore = returns.count
    let secondsBefore = seconds.count
    let identifiesBefore = transport.identifies.count
    refuse()
    await visit()
    await save(.school, .coach)
    XCTAssertEqual(returns.count, returnsBefore, label)
    XCTAssertEqual(seconds.count, secondsBefore, label)
    XCTAssertEqual(transport.identifies.count, identifiesBefore, label)
    XCTAssertEqual(Analytics.defaults.string(forKey: "analytics.secondActionKind.u1"), "school", label)
    allow()
    await visit()
    await save(.coach)
    XCTAssertEqual(returns.count, returnsBefore + 1, "\(label), retried")
    XCTAssertEqual(seconds.count, secondsBefore + 1, "\(label), retried")
  }

  func testFailedRead_sendsNothing_andLeavesTheMarkUnused() async {
    await assertRefusedThenRetried("failed", refuse: { readFails = true }, allow: { readFails = false })
  }

  func testEmptyRead_sendsNothing_andLeavesTheMarkUnused() async {
    let row = server
    await assertRefusedThenRetried("no row", refuse: { server = nil }, allow: { server = row })
  }

  func testOptOutMadeElsewhere_sendsNothing_andLeavesTheMarkUnused() async {
    let row = server!
    await assertRefusedThenRetried(
      "opted out", refuse: { server = .init(analyticsOptOut: true, createdAt: row.createdAt) },
      allow: { server = row })
  }

  func testUnsetServerSetting_sendsNothing_andLeavesTheMarkUnused() async {
    let row = server!
    await assertRefusedThenRetried(
      "null", refuse: { server = .init(analyticsOptOut: nil, createdAt: row.createdAt) },
      allow: { server = row })
  }

  func testChecksRunAgainAfterTheRead() async {
    let original = account!
    let changes: [(String, () -> Void)] = [
      ("signed out", { self.account = nil }),
      ("another account", { self.account = self.user("u2", createdAt: original.createdAt) }),
      ("opted out in the account", { self.account = original.withAnalyticsOptOut(true) }),
      ("setting unknown", { self.account = original.withAnalyticsOptOut(nil) }),
      ("opted out on this device", { Analytics.applyConsent(optOut: true) })
    ]
    for (label, change) in changes {
      Analytics.defaults.removeObject(forKey: "analytics.returnedWithin7DaysSent.u1")
      account = original
      Analytics.applyConsent(optOut: false)
      duringRead = change
      await visit()
      XCTAssertTrue(returns.isEmpty, label)
      XCTAssertNil(Analytics.defaults.object(forKey: "analytics.returnedWithin7DaysSent.u1"), label)
    }
  }

  func testOverlappingTriggers_readAndSendOnce() async {
    let subject = makeSubject()
    holdsReads = true
    let first = subject.recordReturnVisit()
    await waitForHeldRead()
    let second = subject.recordReturnVisit()
    releaseReads()
    await first?.value
    await second?.value

    XCTAssertEqual(reads.count, 1)
    XCTAssertEqual(returns.count, 1)
  }

  func testOverlappingSaves_readAndSendOnce() async {
    let subject = makeSubject()
    subject.recordAction(.school, by: "u1")
    holdsReads = true
    let first = subject.recordAction(.coach, by: "u1")
    await waitForHeldRead()
    let second = subject.recordAction(.event, by: "u1")
    releaseReads()
    await first?.value
    await second?.value

    XCTAssertEqual(reads.count, 1)
    XCTAssertEqual(seconds.count, 1)
  }

  /// One event's read in flight must not swallow the other.
  func testBothEventsInFlight_bothSend() async {
    let subject = makeSubject()
    subject.recordAction(.school, by: "u1")
    holdsReads = true
    let visit = subject.recordReturnVisit()
    let action = subject.recordAction(.coach, by: "u1")
    for _ in 0..<1000 where held.count < 2 { await Task.yield() }
    releaseReads()
    await visit?.value
    await action?.value

    XCTAssertEqual(returns.count, 1)
    XCTAssertEqual(seconds.count, 1)
  }

  func testFailedReadInFlight_doesNotBlockALaterTrigger() async {
    let subject = makeSubject()
    readFails = true
    await visit(subject)
    readFails = false
    await visit(subject)
    XCTAssertEqual(returns.count, 1)
  }

  func testMarkIsWrittenBeforeTheEventIsSent() async {
    let spy = MarkSpyTransport(key: "analytics.returnedWithin7DaysSent.u1")
    Analytics.transport = spy
    await visit()
    XCTAssertEqual(spy.markedWhenCaptured, true)
  }

}

// MARK: - The real read and visits

extension RetentionAnalyticsTests {

  private func manager(status: Int, body: String, requests: @escaping (URLRequest) -> Void) -> SupabaseManager {
    StubURLProtocol.handler = { request in
      requests(request)
      let response = HTTPURLResponse(
        url: request.url!, statusCode: status, httpVersion: nil,
        headerFields: ["Content-Type": "application/json"])!
      return (response, Data(body.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return SupabaseManager(client: SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!, supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))))
  }

  func testServerAccount_readsThisAccountsRow() async throws {
    let seen = RequestBox()
    let manager = manager(
      status: 200, body: #"[{"analytics_opt_out":true,"created_at":"2027-03-01T15:00:00.5+00:00"}]"#,
      requests: { seen.request = $0 })
    defer { StubURLProtocol.handler = nil }

    let row = try await RetentionAnalytics.serverAccount(id: "u1", using: manager)

    XCTAssertEqual(row?.analyticsOptOut, true)
    XCTAssertEqual(row?.createdAt, "2027-03-01T15:00:00.5+00:00")
    let url = try XCTUnwrap(seen.request?.url?.absoluteString.removingPercentEncoding)
    XCTAssertTrue(url.contains("/rest/v1/users"), url)
    XCTAssertTrue(url.contains("id=eq.u1"), url)
    XCTAssertTrue(url.contains("select=analytics_opt_out,created_at"), url)
    XCTAssertEqual(seen.request?.httpMethod, "GET")
  }

  func testServerAccount_emptyAnswerIsNil_andRefusalThrows() async throws {
    defer { StubURLProtocol.handler = nil }
    let empty = try await RetentionAnalytics.serverAccount(
      id: "u1", using: manager(status: 200, body: "[]", requests: { _ in }))
    XCTAssertNil(empty)
    let refused = manager(status: 401, body: #"{"message":"denied"}"#, requests: { _ in })
    do {
      _ = try await RetentionAnalytics.serverAccount(id: "u1", using: refused)
      XCTFail("expected the read to throw")
    } catch {}
  }

  // MARK: - What counts as a visit

  @Observable
  final class AppScene {
    nonisolated deinit {}
    var phase: ScenePhase = .background
    fileprivate var account: User?
  }

  private struct Host: View {
    let scene: AppScene
    let onVisit: () -> Void
    var body: some View {
      Color.clear
        .tracksReturnVisits(account: scene.account, record: onVisit)
        .environment(\.scenePhase, scene.phase)
    }
  }

  private func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }

  func testVisit_isAppInFrontWhileSignedIn() async throws {
    let scene = AppScene()
    var visits = 0
    let window = host(scene) { visits += 1 }
    defer { window.isHidden = true }

    scene.account = user(createdAt: "2027-03-01T15:00:00Z")
    try await settle()
    XCTAssertEqual(visits, 0, "signed in, in the background")
    scene.phase = .inactive
    try await settle()
    XCTAssertEqual(visits, 0, "not in front yet")
    scene.phase = .active
    try await settle()
    XCTAssertEqual(visits, 1, "launch")
    scene.phase = .background
    try await settle()
    scene.phase = .active
    try await settle()
    XCTAssertEqual(visits, 2, "return to the front")
    scene.account = nil
    try await settle()
    XCTAssertEqual(visits, 2, "signed out")
    scene.account = user(createdAt: "2027-03-01T15:00:00Z")
    try await settle()
    XCTAssertEqual(visits, 3, "sign-in while in front")
  }

  private func host(_ scene: AppScene, onVisit: @escaping () -> Void) -> UIWindow {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
    window.rootViewController = UIHostingController(rootView: Host(scene: scene, onVisit: onVisit))
    window.isHidden = false
    return window
  }

  func testVisit_countsAnAppAlreadyInFrontAndSignedIn() async throws {
    let scene = AppScene()
    scene.phase = .active
    scene.account = user(createdAt: "2027-03-01T15:00:00Z")
    var visits = 0
    let window = host(scene) { visits += 1 }
    defer { window.isHidden = true }
    try await settle()
    XCTAssertEqual(visits, 1)
  }

  /// An account that loads without its setting or signup date is looked at again when they arrive.
  func testVisit_isRecheckedWhenTheAccountsDetailsArrive() async throws {
    let scene = AppScene()
    scene.phase = .active
    scene.account = user(createdAt: "2027-03-02T15:00:00Z", optOut: nil)
    var visits = 0
    let window = host(scene) { visits += 1 }
    defer { window.isHidden = true }
    try await settle()
    scene.account = user(createdAt: "2027-03-02T15:00:00Z", optOut: false)
    try await settle()
    XCTAssertEqual(visits, 2, "setting arrived")
    scene.account = user(createdAt: "2027-03-01T15:00:00Z", optOut: false)
    try await settle()
    XCTAssertEqual(visits, 3, "signup date arrived")
  }

  func testAppRoot_tracksReturnVisits() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let source = try String(
      contentsOf: root.appendingPathComponent("TheRecruitingCompass/TheRecruitingCompassApp.swift"), encoding: .utf8)
    XCTAssertTrue(source.contains(".tracksReturnVisits(account: authManager.isAuthenticated ? authManager.user : nil)"))
  }
}

private final class RequestBox: @unchecked Sendable {
  var request: URLRequest?
}

private final class MarkSpyTransport: AnalyticsTransport, @unchecked Sendable {
  private let key: String
  private(set) var markedWhenCaptured: Bool?
  init(key: String) { self.key = key }
  func capture(_ event: String, properties: [String: Any]) { markedWhenCaptured = Analytics.defaults.bool(forKey: key) }
  func identify(userId: String, properties: [String: Any]) {}
  func reset() {}
  func optOut() {}
  func optIn() {}
  func unsetPersonProperties(_ keys: [String]) {}
  func clearPersistedPersonProperties() {}
  func screen(_ name: String, properties: [String: Any]) {}
}
