import XCTest
@testable import TheRecruitingCompass

final class PayerClaimClientTests: XCTestCase {
  override func tearDown() {
    StubURLProtocol.handler = nil
    super.tearDown()
  }

  private func makeClient(token: String? = "tok") -> PayerClaimClient {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return PayerClaimClient(
      session: URLSession(configuration: config),
      baseURLOverride: URL(string: "https://test.local")!,
      accessTokenProvider: { token.map { AccountToken(userId: "user-1", accessToken: $0) } }
    )
  }

  private func respond(_ status: Int) {
    StubURLProtocol.handler = { request in
      (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data("{}".utf8))
    }
  }

  private func claimError(_ client: PayerClaimClient, userId: String = "user-1") async -> PayerClaimError? {
    do {
      try await client.claim(originalTransactionId: "2000000111", userId: userId)
      return nil
    } catch {
      return error as? PayerClaimError
    }
  }

  func test_postsTheTransactionIdWithBearerAuthAndClientHeaders() async throws {
    StubURLProtocol.handler = { request in
      XCTAssertEqual(request.httpMethod, "POST")
      XCTAssertEqual(request.url?.path, "/api/billing/claim")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
      XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client-Platform"), "ios")
      XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
      let body = request.httpBody ?? request.httpBodyStream.map { stream -> Data in
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
          let read = stream.read(&buffer, maxLength: buffer.count)
          if read <= 0 { break }
          data.append(buffer, count: read)
        }
        return data
      }
      XCTAssertEqual(body.flatMap { String(data: $0, encoding: .utf8) }, #"{"originalTransactionId":"2000000111"}"#)
      return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data())
    }
    try await makeClient().claim(originalTransactionId: "2000000111", userId: "user-1")
  }

  func test_aServerErrorAndAThrottleAreRetryable() async {
    respond(503)
    let serverError = await claimError(makeClient())
    XCTAssertEqual(serverError, .transient)
    respond(429)
    let throttled = await claimError(makeClient())
    XCTAssertEqual(throttled, .transient)
  }

  func test_noConnectionIsRetryable() async {
    StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
    let error = await claimError(makeClient())
    XCTAssertEqual(error, .transient)
  }

  func test_aRefusalIsFinal() async {
    respond(400)
    let error = await claimError(makeClient())
    XCTAssertEqual(error, .rejected(400))
    XCTAssertFalse(error?.isRetryable ?? true)
  }

  func test_signedOutSendsNothing() async {
    StubURLProtocol.handler = { _ in
      XCTFail("a claim must not be sent without a session")
      throw URLError(.badURL)
    }
    let error = await claimError(makeClient(token: nil))
    XCTAssertEqual(error, .unauthenticated)
  }

  func test_onlyTheStartingAccountsTokenIsSent() async {
    StubURLProtocol.handler = { _ in
      XCTFail("only the starting account may send this claim")
      throw URLError(.badURL)
    }
    let error = await claimError(makeClient(), userId: "user-2")
    XCTAssertEqual(error, .accountChanged)
    XCTAssertFalse(error?.isRetryable ?? true)
  }

  func test_theAccountIdMatchesWhateverItsCase() async {
    respond(200)
    let error = await claimError(makeClient(), userId: "USER-1")
    XCTAssertNil(error)
  }

  func test_everyAttemptStaysWithTheStartingAccount() async {
    let tokens = TokenSequence(["user-1", "user-2"])
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let client = PayerClaimClient(
      session: URLSession(configuration: config),
      baseURLOverride: URL(string: "https://test.local")!,
      accessTokenProvider: { tokens.next() }
    )
    let requests = SleepRecorder()
    StubURLProtocol.handler = { request in
      requests.record(.zero)
      let status = requests.waits.count == 1 ? 503 : 200
      return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data())
    }
    let defaults = UserDefaults(suiteName: "PayerClaims-\(UUID())")!
    let kit = FakeStoreKitTransactions(latestByProduct: ["p": "1"], entitlementIds: ["1"])
    let service = PayerClaimService(sender: client, storeKit: kit, defaults: defaults, sleep: { _ in })

    let accepted = await service.claimPurchase(productId: "p", userId: "user-1")

    XCTAssertFalse(accepted)
    XCTAssertEqual(requests.waits.count, 1)
    let relaunch = FakeClaimSender()
    await makeClaimService(sender: relaunch, storeKit: kit, defaults: defaults).claimUnacknowledged(userId: "user-1")
    XCTAssertEqual(relaunch.sent, ["1"], "an unaccepted claim is sent again")
  }
}

/// Hands out a token for each account in turn, then repeats the last one.
final class TokenSequence: @unchecked Sendable {
  private let lock = NSLock()
  private var userIds: [String]

  init(_ userIds: [String]) { self.userIds = userIds }

  func next() -> AccountToken {
    lock.withLock {
      let userId = userIds.count > 1 ? userIds.removeFirst() : userIds[0]
      return AccountToken(userId: userId, accessToken: "tok-\(userId)")
    }
  }
}
