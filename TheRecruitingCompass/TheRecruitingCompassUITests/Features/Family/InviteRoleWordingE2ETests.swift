import Network
import XCTest

/// The signed-out invite screen names the role in plain words. A stub in the test process answers the public
/// invite lookup, so no Supabase stack or web server is needed and nothing can reach production.
final class InviteRoleWordingE2ETests: XCTestCase {
  private var stub: InviteLookupStub?

  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }

  override func tearDown() {
    stub?.stop()
    stub = nil
    super.tearDown()
  }

  @MainActor
  func testPlayerInviteReadsAsAthlete() throws {
    let app = try openInvite(#""role":"player""#)

    XCTAssertTrue(app.staticTexts["You've been invited to join as an athlete."].waitForExistence(timeout: 20))
    XCTAssertFalse(app.staticTexts["You've been invited to join as a player."].exists)
  }

  @MainActor
  func testParentInviteWithInviterReadsAsParent() throws {
    let app = try openInvite(#""role":"parent","inviterName":"Sam""#)

    XCTAssertTrue(app.staticTexts["Sam invited you as a parent."].waitForExistence(timeout: 20))
  }

  @MainActor
  private func openInvite(_ roleFields: String) throws -> XCUIApplication {
    let body = #"{"invitationId":"1","invitedEmail":"invitee@example.com","familyName":"Test Family",\#(roleFields)}"#
    let server = try InviteLookupStub(inviteBody: body)
    stub = server
    let baseURL = try server.start()

    let app = XCUIApplication()
    E2ETestEnvironment.configure(app)
    app.launchEnvironment["SUPABASE_URL"] = baseURL
    app.launchEnvironment["API_BASE_URL"] = baseURL
    app.open(try XCTUnwrap(URL(string: "https://myrecruitingcompass.com/join?token=ui-test-token")))
    return app
  }
}

private final class InviteLookupStub: @unchecked Sendable {
  private let listener: NWListener
  private let inviteBody: String
  private let queue = DispatchQueue(label: "invite-lookup-stub")

  init(inviteBody: String) throws {
    let parameters = NWParameters.tcp
    parameters.requiredInterfaceType = .loopback
    listener = try NWListener(using: parameters)
    self.inviteBody = inviteBody
  }

  func start() throws -> String {
    let ready = DispatchSemaphore(value: 0)
    listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
    listener.newConnectionHandler = { [weak self] in self?.serve($0) }
    listener.start(queue: queue)
    guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
      throw URLError(.cannotConnectToHost)
    }
    return "http://127.0.0.1:\(port.rawValue)"
  }

  func stop() {
    listener.cancel()
  }

  private func serve(_ connection: NWConnection) {
    connection.start(queue: queue)
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [inviteBody] data, _, _, _ in
      let request = data.flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
      let isLookup = request.hasPrefix("GET /api/family/invite/")
      let body = isLookup ? inviteBody : "{}"
      let response = "HTTP/1.1 \(isLookup ? "200 OK" : "404 Not Found")\r\nContent-Type: application/json\r\n"
        + "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
      connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
    }
  }
}
