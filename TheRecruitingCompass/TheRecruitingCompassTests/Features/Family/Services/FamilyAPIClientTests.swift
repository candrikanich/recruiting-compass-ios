import XCTest
@testable import TheRecruitingCompass

/// Pins the wire contract for the family routes the app calls on the web API
/// (server/api/family/code/regenerate.post.ts, server/api/family/members/[memberId].delete.ts).
final class FamilyAPIClientTests: XCTestCase {
  private let baseURL = URL(string: "https://api.test.invalid")!

  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func makeClient(baseURL: URL? = URL(string: "https://api.test.invalid")) -> FamilyAPIClient {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return FamilyAPIClient(
      session: URLSession(configuration: config), baseURL: baseURL,
      tokenProvider: { AccountToken(userId: "user-1", accessToken: "tok-1") }
    )
  }

  private func respond(_ status: Int, _ body: String, capture: @escaping @Sendable (URLRequest) -> Void = { _ in }) {
    StubURLProtocol.handler = { request in
      capture(request)
      let url = request.url!
      return (HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
    }
  }

  func test_regenerateCode_postsToApiRouteWithAuthAndClientHeaders() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    nonisolated(unsafe) var capturedBody: Data?
    respond(200, #"{"success":true,"familyCode":"FAM-NEW123"}"#) {
      captured = $0
      capturedBody = $0.httpBodyStream.flatMap { Self.read($0) } ?? $0.httpBody
    }

    let response = try await makeClient().regenerateCode(familyId: "fam-1")

    XCTAssertEqual(response.familyCode, "FAM-NEW123")
    XCTAssertEqual(captured?.httpMethod, "POST")
    XCTAssertEqual(captured?.url?.path, "/api/family/code/regenerate")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "Authorization"), "Bearer tok-1")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
    let json = try JSONSerialization.jsonObject(with: XCTUnwrap(capturedBody)) as? [String: String]
    XCTAssertEqual(json, ["familyId": "fam-1"])
  }

  func test_removeMember_sendsDeleteToMemberRoute() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    respond(200, #"{"success":true}"#) { captured = $0 }

    try await makeClient().removeMember(memberId: "mem-9")

    XCTAssertEqual(captured?.httpMethod, "DELETE")
    XCTAssertEqual(captured?.url?.path, "/api/family/members/mem-9")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "Authorization"), "Bearer tok-1")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
  }

  func test_removeMember_non2xx_surfacesServerMessage() async {
    respond(403, #"{"statusCode":403,"message":"Only the family owner can remove members"}"#)

    do {
      try await makeClient().removeMember(memberId: "mem-9")
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error.localizedDescription, "Only the family owner can remove members")
    }
  }

  func test_regenerateCode_non2xxWithoutJsonMessage_leavesTheMessageToTheCaller() async {
    respond(502, "<html>bad gateway</html>")

    do {
      _ = try await makeClient().regenerateCode(familyId: "fam-1")
      XCTFail("expected throw")
    } catch {
      guard case FamilyError.noServerMessage = error else { return XCTFail("expected noServerMessage, got \(error)") }
      XCTAssertEqual(FamilyError.userMessage(for: error, fallback: "Caller's sentence."), "Caller's sentence.")
      XCTAssertEqual(error.localizedDescription, "That didn't work. Check your connection and try again.")
    }
  }

  func test_missingBaseURL_throwsConfigurationError() async {
    do {
      try await makeClient(baseURL: nil).removeMember(memberId: "mem-9")
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error.localizedDescription, "App is not configured correctly. Please contact support.")
    }
  }

  func test_joinWithCode_postsFamilyCode() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    respond(200, #"{"success":true}"#) { captured = $0 }

    _ = try await makeClient().joinFamily(familyCode: "FAM-ABC123")

    XCTAssertEqual(captured?.httpMethod, "POST")
    XCTAssertEqual(captured?.url?.path, "/api/family/code/join")
  }

  func test_joinWithCode_decodesFamilyLabel() async throws {
    respond(200, #"{"success":true,"familyId":"f1","familyLabel":"Alex's Family"}"#)

    let response = try await makeClient().joinFamily(familyCode: "FAM-ABC123")

    XCTAssertEqual(response?.displayLabel, "Alex's Family")
  }

  func test_joinWithCode_unreadable2xxBodyReturnsNilInsteadOfThrowing() async throws {
    respond(200, "<html>not json</html>")

    let response = try await makeClient().joinFamily(familyCode: "FAM-ABC123")

    XCTAssertNil(response)
  }

  func test_joinWithCode_conflictStillThrowsServerMessage() async {
    respond(409, #"{"message":"This family already has a player"}"#)

    do {
      _ = try await makeClient().joinFamily(familyCode: "FAM-ABC123")
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error.localizedDescription, "This family already has a player")
    }
  }

  func test_savePlayerDetails_postsWebBodyWithExplicitFamilyUnitId() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    nonisolated(unsafe) var capturedBody: Data?
    respond(200, #"{"success":true}"#) {
      captured = $0
      capturedBody = $0.httpBodyStream.flatMap { Self.read($0) } ?? $0.httpBody
    }
    let details = PendingPlayerDetails(
      firstName: " Sam ", lastName: "Rivera", sport: "Soccer", position: "Goalie",
      graduationYear: 2028, playerDob: "2010-04-02"
    )

    try await makeClient().savePlayerDetails(familyId: "fam-1", details: details)

    XCTAssertEqual(captured?.httpMethod, "POST")
    XCTAssertEqual(captured?.url?.path, "/api/family/player-details")
    XCTAssertEqual(captured?.url?.query, "familyUnitId=fam-1")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "Authorization"), "Bearer tok-1")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(capturedBody)) as? [String: Any])
    XCTAssertEqual(json["playerName"] as? String, "Sam Rivera")
    XCTAssertEqual(json["sport"] as? String, "Soccer")
    XCTAssertEqual(json["position"] as? String, "Goalie")
    XCTAssertEqual(json["graduationYear"] as? Int, 2028)
    XCTAssertEqual(json["playerDob"] as? String, "2010-04-02")
    XCTAssertNil(json["first_name"])
  }

  func test_savePlayerDetails_omitsAbsentOptionalsAndTrimsEmptyLastName() async throws {
    nonisolated(unsafe) var capturedBody: Data?
    respond(200, #"{"success":true}"#) { capturedBody = $0.httpBodyStream.flatMap { Self.read($0) } ?? $0.httpBody }
    let details = PendingPlayerDetails(
      firstName: "Sam", lastName: "", sport: nil, position: nil, graduationYear: nil, playerDob: nil
    )

    try await makeClient().savePlayerDetails(familyId: "fam-1", details: details)

    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(capturedBody)) as? [String: Any])
    XCTAssertEqual(json["playerName"] as? String, "Sam")
    XCTAssertEqual(Set(json.keys), ["playerName"])
  }

  func test_savePlayerDetails_emptyName_isSentAsAnEmptyStringLikeWeb() async throws {
    nonisolated(unsafe) var capturedBody: Data?
    respond(200, #"{"success":true}"#) { capturedBody = $0.httpBodyStream.flatMap { Self.read($0) } ?? $0.httpBody }
    let details = PendingPlayerDetails(
      firstName: "", lastName: "", sport: "Soccer", position: nil, graduationYear: 2028, playerDob: "2010-04-02"
    )

    try await makeClient().savePlayerDetails(familyId: "fam-1", details: details)

    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(capturedBody)) as? [String: Any])
    XCTAssertEqual(json["playerName"] as? String, "")
    XCTAssertEqual(json["graduationYear"] as? Int, 2028)
  }

  func test_savePlayerDetails_404_throwsLikeAnyOtherFailure() async {
    respond(404, #"{"statusCode":404,"message":"Page not found: /api/family/player-details"}"#)

    do {
      try await makeClient().savePlayerDetails(
        familyId: "fam-1",
        details: PendingPlayerDetails(
          firstName: "Sam", lastName: "R", sport: nil, position: nil, graduationYear: nil, playerDob: nil
        )
      )
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error.localizedDescription, "Page not found: /api/family/player-details")
    }
  }

  func test_savePlayerDetails_403_throwsServerMessage() async {
    respond(403, #"{"statusCode":403,"message":"Not a member of this family"}"#)

    do {
      try await makeClient().savePlayerDetails(
        familyId: "fam-1",
        details: PendingPlayerDetails(
          firstName: "Sam", lastName: "R", sport: nil, position: nil, graduationYear: nil, playerDob: nil
        )
      )
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error.localizedDescription, "Not a member of this family")
    }
  }

  // MARK: - fetchPendingAthlete (GET /api/family/pending-athlete, web#1540)

  func test_fetchPendingAthlete_getsTheRouteWithFamilyUnitIdAuthAndClientHeaders() async throws {
    nonisolated(unsafe) var captured: URLRequest?
    respond(200, #"{"pending":{"athleteFirstName":"Riley","graduationYear":2028}}"#) { captured = $0 }

    let pending = try await makeClient().fetchPendingAthlete(familyId: "fam-1")

    XCTAssertEqual(captured?.httpMethod, "GET")
    XCTAssertEqual(captured?.url?.path, "/api/family/pending-athlete")
    let items = captured?.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems }
    XCTAssertEqual(items?.count, 1)
    XCTAssertEqual(items?.first?.name, "familyUnitId")
    XCTAssertEqual(items?.first?.value, "fam-1")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "Authorization"), "Bearer tok-1")
    XCTAssertEqual(captured?.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
    XCTAssertEqual(pending, PendingAthlete(athleteFirstName: "Riley", graduationYear: 2028))
  }

  func test_fetchPendingAthlete_nothingStaged_isNil() async throws {
    respond(200, #"{"pending":null}"#)

    let pending = try await makeClient().fetchPendingAthlete(familyId: "fam-1")

    XCTAssertNil(pending)
  }

  func test_fetchPendingAthlete_nullFieldsDecodeAsNil() async throws {
    respond(200, #"{"pending":{"athleteFirstName":null,"graduationYear":null}}"#)

    let pending = try await makeClient().fetchPendingAthlete(familyId: "fam-1")

    XCTAssertEqual(pending, PendingAthlete(athleteFirstName: nil, graduationYear: nil))
  }

  func test_fetchPendingAthlete_403_throwsServerMessage() async {
    respond(403, #"{"statusCode":403,"message":"Only a parent can see this"}"#)

    do {
      _ = try await makeClient().fetchPendingAthlete(familyId: "fam-1")
      XCTFail("expected throw")
    } catch {
      XCTAssertEqual(error.localizedDescription, "Only a parent can see this")
    }
  }

  private static func read(_ stream: InputStream) -> Data {
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 1024)
    while stream.hasBytesAvailable {
      let count = stream.read(&buffer, maxLength: buffer.count)
      if count <= 0 { break }
      data.append(buffer, count: count)
    }
    return data
  }
}
