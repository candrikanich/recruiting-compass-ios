import XCTest
@testable import TheRecruitingCompass

/// ios#868: the on-device dashboard cache. Data about minors on a shared device, so every miss matters.
@MainActor
final class DashboardCacheTests: XCTestCase {
  nonisolated deinit {}

  private var directory: URL!
  private var cache: DashboardCache!
  private let savedAt = Date(timeIntervalSince1970: 1_800_000_000)
  private let mine = DashboardCacheScope(userId: "u1", familyUnitId: "f1", athleteId: "a1", role: "parent")

  override func setUp() {
    directory = URL.temporaryDirectory.appending(path: "DashboardCacheTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    cache = DashboardCache(directory: directory)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
  }

  private func stored(_ scope: DashboardCacheScope, _ kind: DashboardCacheKind = .summary) -> String? {
    cache.load(String.self, kind, scope: scope)?.value
  }

  private func path(_ scope: DashboardCacheScope) -> URL {
    directory.appending(path: "\(scope.userId)/\(scope.familyUnitId)/\(scope.athleteId).summary.json")
  }

  func testRoundTripKeepsTheValueAndWhenItWasSaved() {
    cache.save("home", .summary, scope: mine, savedAt: savedAt)

    let entry = cache.load(String.self, .summary, scope: mine)

    XCTAssertEqual(entry?.value, "home")
    XCTAssertEqual(entry?.savedAt, savedAt)
  }

  func testAnotherAccountFamilyAthleteRoleOrKindReadsNothing() {
    cache.save("home", .summary, scope: mine, savedAt: savedAt)

    XCTAssertNil(stored(.init(userId: "u2", familyUnitId: "f1", athleteId: "a1", role: "parent")))
    XCTAssertNil(stored(.init(userId: "u1", familyUnitId: "f2", athleteId: "a1", role: "parent")))
    XCTAssertNil(stored(.init(userId: "u1", familyUnitId: "f1", athleteId: "a2", role: "parent")))
    XCTAssertNil(stored(mine, .overview))
    XCTAssertNil(stored(.init(userId: "u1", familyUnitId: "f1", athleteId: "a1", role: "player")))
  }

  /// The owner is repeated inside the file, so a file under the wrong path is still not shown.
  func testAFileWrittenForAnotherOwnerIsDiscardedEvenAtMyPath() throws {
    let theirs = DashboardCacheScope(userId: "u2", familyUnitId: "f1", athleteId: "a1", role: "parent")
    cache.save("theirs", .summary, scope: theirs, savedAt: savedAt)
    try FileManager.default.createDirectory(at: path(mine).deletingLastPathComponent(), withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: path(theirs), to: path(mine))

    XCTAssertNil(stored(mine))
    XCTAssertFalse(FileManager.default.fileExists(atPath: path(mine).path))
  }

  func testAVersionBumpDiscardsOlderEntries() {
    cache.save("home", .summary, scope: mine, savedAt: savedAt)
    var bumped = DashboardCache(directory: directory)
    bumped.version = DashboardCache.currentVersion + 1

    XCTAssertNil(bumped.load(String.self, .summary, scope: mine))
    XCTAssertFalse(FileManager.default.fileExists(atPath: path(mine).path))
  }

  func testAValueThatNoLongerDecodesIsDiscarded() {
    cache.save("home", .summary, scope: mine, savedAt: savedAt)

    XCTAssertNil(cache.load(Int.self, .summary, scope: mine))
    XCTAssertFalse(FileManager.default.fileExists(atPath: path(mine).path))
  }

  func testPurgeAllRemovesEveryAccount() {
    let theirs = DashboardCacheScope(userId: "u2", familyUnitId: "f9", athleteId: "a9", role: "player")
    cache.save("home", .summary, scope: mine, savedAt: savedAt)
    cache.save("theirs", .overview, scope: theirs, savedAt: savedAt)

    cache.purgeAll()

    XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
  }

  func testRetainDropsOtherAccountsAndFamiliesIAmNoLongerIn() {
    let leftFamily = DashboardCacheScope(userId: "u1", familyUnitId: "f2", athleteId: "a1", role: "parent")
    let theirs = DashboardCacheScope(userId: "u2", familyUnitId: "f1", athleteId: "a1", role: "parent")
    for scope in [mine, leftFamily, theirs] { cache.save("x", .summary, scope: scope, savedAt: savedAt) }

    cache.retain(userId: "u1", familyUnitIds: ["f1"])

    XCTAssertEqual(stored(mine), "x")
    XCTAssertNil(stored(leftFamily))
    XCTAssertNil(stored(theirs))
  }

  func testTheCacheIsExcludedFromBackupAndOutsideAnyAppGroup() throws {
    cache.save("home", .summary, scope: mine, savedAt: savedAt)

    let values = try URL(filePath: directory.path).resourceValues(forKeys: [.isExcludedFromBackupKey])

    XCTAssertEqual(values.isExcludedFromBackup, true)
    XCTAssertTrue(DashboardCache.live.directory.path.hasPrefix(URL.applicationSupportDirectory.path))
  }

  // MARK: - Sign-out

  func testSignOutPurgesTheCache() {
    cache.save("home", .summary, scope: mine, savedAt: savedAt)

    UserScopedStateReset.run(
      familyManager: FamilyManager(familyService: MockFamilyService(), authManager: MockAuthManager()),
      nuxProgressManager: NuxProgressManager(service: MockNuxProgressService()),
      onboardingManager: OnboardingManager(),
      entitlementStore: EntitlementStore(service: MockEntitlementService()),
      dashboardCache: cache
    )

    XCTAssertNil(stored(mine))
  }

  func testALaunchThatEndsSignedOutPurgesAndASignedInOneKeeps() {
    cache.save("home", .summary, scope: mine, savedAt: savedAt)

    UserScopedStateReset.sessionCheckFinished(isAuthenticated: true, dashboardCache: cache)
    XCTAssertEqual(stored(mine), "home")

    UserScopedStateReset.sessionCheckFinished(isAuthenticated: false, dashboardCache: cache)
    XCTAssertNil(stored(mine))
  }

  // MARK: - Label

  func testTheNoteSaysWhenTheDashboardWasSavedOrThatTheRefreshFailed() {
    let note = DashboardCacheNote(savedAt: savedAt)

    XCTAssertEqual(note.text(now: savedAt.addingTimeInterval(30)), "Updated just now")
    XCTAssertEqual(note.text(now: savedAt.addingTimeInterval(7200)), "Updated 2 hours ago")
    XCTAssertEqual(
      DashboardCacheNote(savedAt: savedAt, refreshFailed: true).text(now: savedAt),
      "Couldn't refresh. Showing your last view.")
  }
}
