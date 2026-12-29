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
      createdAt: "2026-01-01T00:00:00Z", updatedAt: "2026-01-01T00:00:00Z", role: .player,
      analyticsOptOut: false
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

  func testUnknownSetting_showsSwitchOff_matchingWhatAnalyticsActuallyDoes() {
    auth.user = auth.user.map { User(
      id: $0.id, email: $0.email, emailConfirmedAt: nil, createdAt: $0.createdAt, updatedAt: $0.updatedAt,
      role: $0.role, analyticsOptOut: nil
    ) }
    XCTAssertFalse(makeSUT().isSharing)
  }

  func testTurningOn_fromUnknownSetting_writesFalseAndOptsIn() async {
    auth.user = auth.user.map { User(
      id: $0.id, email: $0.email, emailConfirmedAt: nil, createdAt: $0.createdAt, updatedAt: $0.updatedAt,
      role: $0.role, analyticsOptOut: nil
    ) }
    let sut = makeSUT()

    await sut.setSharing(true)

    XCTAssertEqual(service.writes.first?.optOut, false)
    XCTAssertEqual(auth.user?.analyticsOptOut, false)
    XCTAssertEqual(harness.transport.optInCount, 1)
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
    XCTAssertEqual(auth.user?.analyticsOptOut, false)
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

  // MARK: - Settings footer copy (voice guide; mirrors web's ProfileAnalyticsToggle)

  func testFooter_carriesTheNewCopy() {
    let footer = AnalyticsSharingViewModel.footer
    XCTAssertTrue(footer.contains("never used for advertising"))
    XCTAssertTrue(footer.contains("We still receive error reports either way"))
    XCTAssertTrue(footer.contains("role and graduation year"))
    XCTAssertTrue(footer.contains("off for athletes under 18 unless they turn it on"))
  }

  func testFooter_dropsTheRetiredCopy() {
    let footer = AnalyticsSharingViewModel.footer
    XCTAssertFalse(footer.contains("on every device"))
    XCTAssertFalse(footer.contains("Helps us improve the app"))
  }
}
