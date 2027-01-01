import XCTest
@testable import TheRecruitingCompass

@MainActor
final class GuardianStatusViewModelTests: XCTestCase {
  nonisolated deinit {}
  var sut: GuardianStatusViewModel!
  var mockGuardianService: MockGuardianService!
  var mockAuthManager: MockAuthManager!

  override func setUp() {
    super.setUp()
    mockGuardianService = MockGuardianService()
    mockAuthManager = MockAuthManager()
    mockAuthManager.setMockSession(Session(
      accessToken: "test-token", tokenType: "bearer", expiresIn: 3600,
      expiresAt: Int(Date().timeIntervalSince1970) + 3600, refreshToken: "refresh",
      user: User(id: "u1", email: "player@example.com", emailConfirmedAt: nil,
                 fullName: "Test Player", createdAt: "2026-01-01T00:00:00Z",
                 updatedAt: "2026-01-01T00:00:00Z", role: .player, dateOfBirth: nil)))
    sut = GuardianStatusViewModel(guardianService: mockGuardianService, authManager: mockAuthManager)
  }

  override func tearDown() {
    sut = nil
    mockGuardianService = nil
    mockAuthManager = nil
    super.tearDown()
  }

  func testRefreshWithNoSessionDoesNotCallService() async {
    mockAuthManager.session = nil
    await sut.refresh()
    XCTAssertEqual(mockGuardianService.fetchStatusCallCount, 0)
  }

  func testSecondResendTapWhileTheTokenIsRenewed_sendsOneEmail() async {
    let gate = AsyncGate(blockedEntries: 1)
    mockAuthManager.accessTokenGate = gate
    let first = Task { await sut.resend() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    await sut.resend()
    gate.open()
    await first.value

    XCTAssertEqual(mockGuardianService.resendCallCount, 1)
  }

  func testSecondSendToAnEnteredEmailWhileTheTokenIsRenewed_sendsOneEmail() async {
    let gate = AsyncGate(blockedEntries: 1)
    mockAuthManager.accessTokenGate = gate
    sut.emailInput = "parent@example.com"
    let first = Task { await sut.sendToEnteredEmail() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)

    await sut.sendToEnteredEmail()
    gate.open()
    await first.value

    XCTAssertEqual(mockGuardianService.resendCallCount, 1)
  }

  func testRefreshPopulatesStatusAndIsPending() async {
    mockGuardianService.mockStatus = GuardianStatus(
      locked: true, guardianEmailMasked: "j***@example.com", expiresAt: "2026-12-31T00:00:00Z", status: "pending")

    await sut.refresh()

    XCTAssertEqual(mockGuardianService.fetchStatusCallCount, 1)
    XCTAssertTrue(sut.isPending)
    XCTAssertEqual(sut.status?.guardianEmailMasked, "j***@example.com")
  }

  func testRefreshNotPendingWhenClaimed() async {
    mockGuardianService.mockStatus = GuardianStatus(
      locked: false, guardianEmailMasked: nil, expiresAt: nil, status: "claimed")

    await sut.refresh()

    XCTAssertFalse(sut.isPending)
  }

  func testRefreshFailsOpenOnError() async {
    mockGuardianService.shouldThrowFetchStatusError = true

    await sut.refresh()

    XCTAssertNil(sut.status)
    XCTAssertFalse(sut.isPending, "A failed status check must never fabricate a lock")
  }

  func testHasLoadedFalseBeforeRefresh() {
    XCTAssertFalse(sut.hasLoaded)
  }

  func testHasLoadedTrueAfterSuccessfulRefresh() async {
    await sut.refresh()
    XCTAssertTrue(sut.hasLoaded)
  }

  func testHasLoadedTrueAfterFailedRefresh() async {
    mockGuardianService.shouldThrowFetchStatusError = true
    await sut.refresh()
    XCTAssertTrue(sut.hasLoaded, "A failed lookup fails open so the verify prompt is never lost")
  }

  func testHasLoadedStaysFalseWhenLookupThrowsURLCancelled() async {
    mockGuardianService.shouldThrowFetchStatusError = true
    mockGuardianService.mockErrorToThrow = URLError(.cancelled)
    await sut.refresh()
    XCTAssertFalse(sut.hasLoaded, "A cancelled lookup is not an answer; the task re-runs on return")
  }

  func testHasLoadedStaysFalseWhenTaskIsCancelled() async {
    mockGuardianService.shouldThrowFetchStatusError = true
    let task = Task { await sut.refresh() }
    task.cancel()
    await task.value
    XCTAssertFalse(sut.hasLoaded)
  }

  func testHasLoadedTrueWhenThereIsNoSession() async {
    mockAuthManager.session = nil
    await sut.refresh()
    XCTAssertTrue(sut.hasLoaded)
  }

  func testResendCallsServiceAndSetsMessage() async {
    await sut.resend()
    XCTAssertEqual(mockGuardianService.resendCallCount, 1)
    XCTAssertEqual(sut.resendMessage, "Confirmation email resent.")
  }

  func testResendSurfacesServerError() async {
    mockGuardianService.shouldThrowResendError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(410, message: "This confirmation request has expired. Please contact support.")

    await sut.resend()

    XCTAssertEqual(sut.resendMessage, "This confirmation request has expired. Please contact support.")
  }

  // MARK: - Invite / change email (ios#307)

  private func status(_ value: String, locked: Bool = true) -> GuardianStatus {
    GuardianStatus(locked: locked, guardianEmailMasked: nil, expiresAt: nil, status: value)
  }

  func testNoneExpiredRevokedStatusesNeedAGuardianInvite() async {
    for value in ["none", "expired", "revoked"] {
      mockGuardianService.mockStatus = status(value)
      await sut.refresh()
      XCTAssertTrue(sut.needsGuardianInvite, "\(value) should show the invite form")
    }
  }

  func testPendingAndClaimedStatusesDoNotNeedAnInvite() async {
    for value in ["pending", "claimed"] {
      mockGuardianService.mockStatus = status(value)
      await sut.refresh()
      XCTAssertFalse(sut.needsGuardianInvite, "\(value) is not an invite state")
    }
  }

  func testNoStatusDoesNotNeedAnInvite() {
    XCTAssertFalse(sut.needsGuardianInvite)
  }

  func testSendInviteResendsWithTypedEmailTrimmed() async {
    mockGuardianService.mockStatus = status("none")
    await sut.refresh()
    sut.emailInput = "  parent@example.com \n"

    await sut.sendToEnteredEmail()

    XCTAssertEqual(mockGuardianService.capturedResendEmails, ["parent@example.com"])
    XCTAssertEqual(sut.resendMessage, "Invite sent.")
  }

  func testSendToChangedEmailSaysSentToNewAddress() async {
    mockGuardianService.mockStatus = status("pending")
    await sut.refresh()
    sut.beginChangingEmail()
    sut.emailInput = "new@example.com"

    await sut.sendToEnteredEmail()

    XCTAssertEqual(mockGuardianService.capturedResendEmails, ["new@example.com"])
    XCTAssertEqual(sut.resendMessage, "Sent to the new address.")
  }

  func testSendWithBlankEmailDoesNotCallService() async {
    sut.emailInput = "   "
    XCTAssertFalse(sut.canSendEnteredEmail)
    await sut.sendToEnteredEmail()
    XCTAssertEqual(mockGuardianService.resendCallCount, 0)
  }

  func testSuccessfulSendRefreshesStatusAndClearsForm() async {
    mockGuardianService.mockStatus = status("none")
    await sut.refresh()
    mockGuardianService.mockStatus = status("pending")
    sut.beginChangingEmail()
    sut.emailInput = "parent@example.com"

    await sut.sendToEnteredEmail()

    XCTAssertEqual(sut.status?.status, "pending")
    XCTAssertEqual(sut.emailInput, "")
    XCTAssertFalse(sut.isChangingEmail)
  }

  func testFailedSendShowsServerMessageAndKeepsTypedEmail() async {
    mockGuardianService.shouldThrowResendError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(
      400, message: "Enter a valid email address.")
    sut.emailInput = "nope"

    await sut.sendToEnteredEmail()

    XCTAssertEqual(sut.resendMessage, "Enter a valid email address.")
    XCTAssertEqual(sut.emailInput, "nope")
  }

  func testRateLimitedSendShowsRateLimitCopy() async {
    mockGuardianService.shouldThrowResendError = true
    mockGuardianService.mockErrorToThrow = GuardianServiceError.server(429, message: nil)
    sut.emailInput = "parent@example.com"

    await sut.sendToEnteredEmail()

    XCTAssertEqual(sut.resendMessage, AuthError.tooManyAttempts(retryAfter: nil).errorDescription)
  }

  func testPlainResendStillSendsNoEmail() async {
    await sut.resend()
    XCTAssertEqual(mockGuardianService.capturedResendEmails, [nil])
  }

  func testCancelChangingEmailClearsForm() {
    sut.beginChangingEmail()
    sut.emailInput = "x@example.com"
    sut.cancelChangingEmail()
    XCTAssertFalse(sut.isChangingEmail)
    XCTAssertEqual(sut.emailInput, "")
  }

  func testConcurrentSendsReachServiceOnce() async {
    mockGuardianService.resendDelay = .milliseconds(200)
    sut.emailInput = "parent@example.com"

    async let first: Void = sut.sendToEnteredEmail()
    async let second: Void = sut.sendToEnteredEmail()
    _ = await (first, second)

    XCTAssertEqual(mockGuardianService.resendCallCount, 1)
  }

  func testConcurrentPlainResendsReachServiceOnce() async {
    mockGuardianService.resendDelay = .milliseconds(200)

    async let first: Void = sut.resend()
    async let second: Void = sut.resend()
    _ = await (first, second)

    XCTAssertEqual(mockGuardianService.resendCallCount, 1)
  }

  func testCannotSendWhileASendIsInFlight() async {
    sut.emailInput = "parent@example.com"
    XCTAssertTrue(sut.canSendEnteredEmail)
    var canSendMidFlight: Bool?
    mockGuardianService.onResend = { [sut] in canSendMidFlight = sut?.canSendEnteredEmail }

    await sut.sendToEnteredEmail()

    XCTAssertEqual(canSendMidFlight, false)
  }

  func testErrorMessageIsFlaggedAndSuccessIsNot() async {
    mockGuardianService.shouldThrowResendError = true
    sut.emailInput = "parent@example.com"
    await sut.sendToEnteredEmail()
    XCTAssertTrue(sut.resendMessageIsError)

    mockGuardianService.shouldThrowResendError = false
    await sut.sendToEnteredEmail()
    XCTAssertFalse(sut.resendMessageIsError)

    mockGuardianService.shouldThrowResendError = true
    await sut.resend()
    XCTAssertTrue(sut.resendMessageIsError)
    mockGuardianService.shouldThrowResendError = false
    await sut.resend()
    XCTAssertFalse(sut.resendMessageIsError)
  }
}
