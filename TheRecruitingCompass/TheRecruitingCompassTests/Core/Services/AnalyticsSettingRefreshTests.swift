import XCTest
@testable import TheRecruitingCompass

/// ios#956: a session refresh that read the account before "Share usage analytics" changed must not put the
/// old setting back, where a later launch would turn analytics on again.
@MainActor
final class AnalyticsSettingRefreshTests: AccountChangeTestCase {
  nonisolated deinit {}

  // MARK: - Opting out while a refresh is reading

  func testOptOutDuringRefresh_isKeptInMemoryAndInTheSavedSession() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    await setSharing(false, auth)
    transport.clearRecordedCalls()

    let refreshed = try await finish(refresh).get()

    XCTAssertEqual(refreshed.analyticsOptOut, true)
    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(auth.session?.user.analyticsOptOut, true)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, true)
    XCTAssertEqual(transport.optInCount, 0)
  }

  func testOptOutDuringRefresh_nextLaunchOffline_neverOptsBackIn() async throws {
    try await optOutDuringRefresh()
    backend.offline = true

    try await assertNextLaunchStaysOff()
  }

  func testOptOutDuringRefresh_nextLaunchWithoutTheProfileRow_neverOptsBackIn() async throws {
    try await optOutDuringRefresh()
    backend.failingRows = [Self.userA]

    try await assertNextLaunchStaysOff()
  }

  /// Without a role in the metadata a failed profile read throws, so the cached session is used as it is.
  func testOptOutDuringRefresh_nextLaunchFromTheCachedSession_neverOptsBackIn() async throws {
    backend.metadataHasRole = false
    try await optOutDuringRefresh()
    backend.failingRows = [Self.userA]

    try await assertNextLaunchStaysOff()
  }

  func testOptOutDuringRefresh_stillTakesTheRestOfTheRow() async throws {
    let auth = try await signedIn(Self.userA)
    backend.setName(Self.userA, "Renamed")
    let refresh = await heldRefresh(auth)
    await setSharing(false, auth)

    _ = await finish(refresh)

    XCTAssertEqual(auth.user?.fullName, "Renamed")
    XCTAssertEqual(auth.user?.analyticsOptOut, true)
  }

  func testOlderRefreshAnsweredAfterANewerOne_keepsTheNewerSetting() async throws {
    let auth = try await signedIn(Self.userA)
    let older = await heldRefresh(auth)
    backend.setOptOut(Self.userA, true)
    _ = try await auth.refreshSession()

    _ = await finish(older)

    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, true)
  }

  /// The newer read says what the app already shows, so nothing visibly changes, but it is still the newer one.
  func testOlderRefreshAnsweredAfterANewerOneThatChangedNothing_keepsTheOptOut() async throws {
    let (auth, older) = try await optedOutHereWithASharingReadHeld()
    _ = try await auth.refreshSession()

    _ = await finish(older)

    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, true)
  }

  func testOptOutRepeatedDuringRefresh_isKept() async throws {
    let (auth, older) = try await optedOutHereWithASharingReadHeld()
    let shown = try XCTUnwrap(auth.user)
    auth.updateUser(shown.withAnalyticsOptOut(true))

    _ = await finish(older)

    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, true)
  }

  func testRefreshWithoutTheProfileRow_keepsTheSetting() async throws {
    for optOut in [true, false] {
      backend.failingRows = []
      backend.setOptOut(Self.userA, optOut)
      let auth = try await signedIn(Self.userA)
      backend.failingRows = [Self.userA]

      _ = try await auth.refreshSession()

      XCTAssertEqual(auth.user?.analyticsOptOut, optOut)
      XCTAssertEqual(savedSession?.user.analyticsOptOut, optOut)
    }
  }

  // MARK: - Opting in, and changes made elsewhere

  func testOptInDuringRefresh_isKept() async throws {
    backend.setOptOut(Self.userA, true)
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    await setSharing(true, auth)

    _ = await finish(refresh)

    XCTAssertEqual(auth.user?.analyticsOptOut, false)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, false)
    XCTAssertFalse(Analytics.isOptedOut)
  }

  func testOptOutThenBackIn_nextLaunchShares() async throws {
    let auth = try await signedIn(Self.userA)
    await setSharing(false, auth)
    await setSharing(true, auth)
    _ = try await auth.refreshSession()

    let relaunched = await launch()

    XCTAssertEqual(relaunched.user?.analyticsOptOut, false)
    XCTAssertFalse(Analytics.isOptedOut)
    XCTAssertEqual(transport.identifies.last?.userId, Self.userA)
  }

  func testOptOutOnAnotherDevice_arrivesOnRefreshAndStopsAnalytics() async throws {
    let auth = try await signedIn(Self.userA)
    XCTAssertFalse(Analytics.isOptedOut)
    backend.setOptOut(Self.userA, true)

    _ = try await auth.refreshSession()

    XCTAssertEqual(auth.user?.analyticsOptOut, true)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, true)
    XCTAssertTrue(Analytics.isOptedOut)
  }

  func testRefreshWithNoChange_leavesAnalyticsAlone() async throws {
    let auth = try await signedIn(Self.userA)
    transport.clearRecordedCalls()
    let optOutsBefore = transport.optOutCount

    _ = try await auth.refreshSession()

    XCTAssertEqual(transport.optInCount, 0)
    XCTAssertEqual(transport.optOutCount, optOutsBefore)
  }

  // MARK: - Launch

  func testDuringLaunch_theSettingCannotBeChanged() async throws {
    _ = try await signedIn(Self.userA)
    backend.hold(.profileRow)
    let auth = startLaunch()
    await waitForHeld(.profileRow)
    let service = AcceptingConsentService(backend: backend)

    await AnalyticsSharingViewModel(authManager: auth, service: service).setSharing(false)

    XCTAssertNil(auth.user)
    XCTAssertEqual(service.saves, 0)
    backend.release(.profileRow)
    await finishedChecking(auth)
  }

  // MARK: - Helpers

  private func setSharing(_ sharing: Bool, _ auth: AuthManager) async {
    await AnalyticsSharingViewModel(authManager: auth, service: AcceptingConsentService(backend: backend))
      .setSharing(sharing)
    XCTAssertEqual(savedSession?.user.analyticsOptOut, !sharing, "precondition: the choice was accepted and saved")
  }

  /// Opted out here, back in on another device (which the held refresh read), then out again there.
  private func optedOutHereWithASharingReadHeld() async throws
    -> (AuthManager, Task<TheRecruitingCompass.User, Error>) {
    backend.setOptOut(Self.userA, true)
    let auth = try await signedIn(Self.userA)
    backend.setOptOut(Self.userA, false)
    let older = await heldRefresh(auth)
    backend.setOptOut(Self.userA, true)
    return (auth, older)
  }

  private func optOutDuringRefresh() async throws {
    let auth = try await signedIn(Self.userA)
    let refresh = await heldRefresh(auth)
    await setSharing(false, auth)
    _ = try await finish(refresh).get()
  }

  private func assertNextLaunchStaysOff(file: StaticString = #filePath, line: UInt = #line) async throws {
    transport.clearRecordedCalls()
    let identifiesBefore = transport.identifies.count

    let relaunched = await launch()

    XCTAssertTrue(relaunched.isAuthenticated, "precondition: the account is restored", file: file, line: line)
    XCTAssertEqual(transport.optInCount, 0, "opted back in", file: file, line: line)
    XCTAssertEqual(transport.identifies.count, identifiesBefore, "identified", file: file, line: line)
    XCTAssertTrue(Analytics.isOptedOut, file: file, line: line)
  }
}

@MainActor
private final class AcceptingConsentService: AnalyticsConsentManaging {
  nonisolated deinit {}
  private let backend: FakeAccountBackend
  private(set) var saves = 0

  init(backend: FakeAccountBackend) { self.backend = backend }

  func setOptOut(_ optOut: Bool, userId: String) async throws {
    saves += 1
    backend.setOptOut(userId, optOut)
  }
}
