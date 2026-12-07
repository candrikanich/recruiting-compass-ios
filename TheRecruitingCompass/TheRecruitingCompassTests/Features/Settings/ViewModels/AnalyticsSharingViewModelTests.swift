import XCTest
@testable import TheRecruitingCompass

@MainActor
private final class StubAnalyticsConsentService: AnalyticsConsentManaging {
  var result: Result<Void, Error> = .success(())
  private(set) var writes: [(userId: String, optOut: Bool)] = []

  func setOptOut(_ optOut: Bool, userId: String) async throws {
    writes.append((userId, optOut))
    try result.get()
  }
}

@MainActor
final class AnalyticsSharingViewModelTests: XCTestCase {
  nonisolated deinit {}
  private var harness: AnalyticsHarness!
  private var service: StubAnalyticsConsentService!
  private var auth: MockAuthManager!

  override func setUp() {
    super.setUp()
    harness = AnalyticsHarness()
    service = StubAnalyticsConsentService()
    auth = MockAuthManager()
    auth.user = User(
      id: "user-1", email: "pat@example.com", emailConfirmedAt: nil,
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player
    )
  }

  override func tearDown() {
    harness.restore()
    harness = nil
    service = nil
    auth = nil
    super.tearDown()
  }

  private func makeSUT() -> AnalyticsSharingViewModel {
    AnalyticsSharingViewModel(authManager: auth, service: service)
  }

  func testDefault_isSharing() {
    XCTAssertTrue(makeSUT().isSharing)
  }

  func testReflectsOptedOutAccount() {
    auth.user = auth.user?.withAnalyticsOptOut(true)
    XCTAssertFalse(makeSUT().isSharing)
  }

  func testTurningOff_writesUsersRowThenOptsOutLocally() async {
    let sut = makeSUT()

    await sut.setSharing(false)

    XCTAssertEqual(service.writes.first?.optOut, true)
    XCTAssertEqual(service.writes.first?.userId, "user-1")
    XCTAssertFalse(sut.isSharing)
    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(harness.transport.optOutCount, 1)
    XCTAssertEqual(harness.transport.resetCount, 1)
    XCTAssertNil(sut.errorMessage)
  }

  func testTurningBackOn_clearsFlagAndOptsIn() async {
    auth.user = auth.user?.withAnalyticsOptOut(true)
    let sut = makeSUT()

    await sut.setSharing(true)

    XCTAssertEqual(service.writes.first?.optOut, false)
    XCTAssertTrue(sut.isSharing)
    XCTAssertEqual(auth.user?.analyticsOptOut, false)
    XCTAssertEqual(harness.transport.optInCount, 1)
  }

  func testWriteFailure_revertsAndDoesNotTouchAnalytics() async {
    service.result = .failure(URLError(.notConnectedToInternet))
    let sut = makeSUT()

    await sut.setSharing(false)

    XCTAssertTrue(sut.isSharing)
    XCTAssertNil(auth.user?.analyticsOptOut)
    XCTAssertEqual(harness.transport.optOutCount, 0)
    XCTAssertEqual(
      sut.errorMessage,
      "Couldn't update your analytics setting. Check your connection and try again."
    )
  }

  func testSignedOut_doesNothing() async {
    auth.user = nil
    let sut = makeSUT()

    await sut.setSharing(false)

    XCTAssertTrue(service.writes.isEmpty)
    XCTAssertEqual(harness.transport.optOutCount, 0)
  }
}
