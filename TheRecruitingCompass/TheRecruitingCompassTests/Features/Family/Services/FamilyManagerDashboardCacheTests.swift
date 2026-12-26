import XCTest
@testable import TheRecruitingCompass

/// ios#868 follow-up: what a membership read no longer lists leaves the device, whether or not Home is ever shown.
@MainActor
final class FamilyManagerDashboardCacheTests: XCTestCase {
  nonisolated deinit {}

  private var directory: URL!
  private var cache: DashboardCache!
  private var auth: MockAuthManager!
  private var service: MockFamilyService!
  private var sut: FamilyManager!

  private let parentId = ParentViewingAthleteFixture.parentUserId

  override func setUp() async throws {
    directory = URL.temporaryDirectory.appending(path: "FamilyCache-\(UUID().uuidString)", directoryHint: .isDirectory)
    cache = DashboardCache(directory: directory)
    auth = MockAuthManager()
    auth.setMockUser(ParentViewingAthleteFixture.parentUser())
    service = MockFamilyService()
    service.stubbedMemberships = [member(parentId, "parent", family: "family-1")]
    service.stubbedFamilyMembers = [
      member(parentId, "parent", family: "family-1"), member("athlete-1", "player", family: "family-1")
    ]
    sut = FamilyManager(
      familyService: service, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService(),
      defaults: UserDefaults(suiteName: "FamilyCache-\(UUID().uuidString)")!, dashboardCache: cache
    )
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: directory)
    sut = nil
  }

  private func member(_ userId: String, _ role: String, family: String) -> FamilyMember {
    FamilyMember(
      id: "\(family)-\(userId)", userId: userId, familyUnitId: family, role: role, addedAt: nil, user: nil)
  }

  private func scope(family: String = "family-1", athlete: String = "athlete-1") -> DashboardCacheScope {
    DashboardCacheScope(userId: parentId, familyUnitId: family, athleteId: athlete, role: "parent")
  }

  private func seed(_ scopes: DashboardCacheScope...) {
    for scope in scopes {
      cache.save("summary", .summary, scope: scope, savedAt: .now)
      cache.save("overview", .overview, scope: scope, savedAt: .now)
    }
  }

  private func stored(_ scope: DashboardCacheScope) -> [String] {
    [DashboardCacheKind.summary, .overview].compactMap { cache.load(String.self, $0, scope: scope)?.value }
  }

  func testAMembershipReadDropsAFamilyTheUserIsNoLongerIn() async {
    seed(scope(), scope(family: "family-gone"))

    await sut.loadFamilyData()

    XCTAssertEqual(stored(scope(family: "family-gone")), [])
    XCTAssertEqual(stored(scope()), ["summary", "overview"])
  }

  func testAMembershipReadThatFindsNoFamilyDropsEveryFamily() async {
    service.stubbedMemberships = []
    seed(scope())

    await sut.loadFamilyData()

    XCTAssertEqual(stored(scope()), [])
  }

  func testAFamilyIsDroppedEvenWhenTheRosterReadThenFails() async {
    service.familyUnitIdsToFail = ["family-1"]
    seed(scope(family: "family-gone"))

    await sut.loadFamilyData()

    XCTAssertEqual(stored(scope(family: "family-gone")), [])
  }

  func testAFailedMembershipReadKeepsWhatIsSaved() async {
    service.shouldSucceed = false
    seed(scope(), scope(family: "family-gone"))

    await sut.loadFamilyData()

    XCTAssertEqual(stored(scope()), ["summary", "overview"])
    XCTAssertEqual(stored(scope(family: "family-gone")), ["summary", "overview"])
  }

  func testAReadThatLandsAfterSignOutTouchesNothing() async {
    seed(scope(family: "family-gone"))
    service.getMembershipsGate = { [unowned self] in await MainActor.run { sut.reset() } }

    await sut.loadFamilyData()

    XCTAssertEqual(stored(scope(family: "family-gone")), ["summary", "overview"])
  }

  func testAnAthleteWhoLeftTheFamilyIsDroppedAndTheOthersStay() async {
    let own = scope(athlete: parentId)
    seed(scope(), scope(athlete: "athlete-gone"), own)

    await sut.loadFamilyData()

    XCTAssertEqual(stored(scope(athlete: "athlete-gone")), [])
    XCTAssertEqual(stored(scope()), ["summary", "overview"])
    XCTAssertEqual(stored(own), ["summary", "overview"])
  }

  func testAMemberWhoIsNoLongerAPlayerIsNotKeptAsAnAthlete() async {
    service.stubbedFamilyMembers = [
      member(parentId, "parent", family: "family-1"), member("athlete-1", "parent", family: "family-1")
    ]
    seed(scope())

    await sut.loadFamilyData()

    XCTAssertEqual(stored(scope()), [])
  }

  func testAnAthleteWhoLeftAFamilyThatIsNotSelectedIsDropped() async {
    service.stubbedMemberships = [
      member(parentId, "parent", family: "family-1"), member(parentId, "parent", family: "family-2")
    ]
    service.familyPlayersStub = [
      FamilyPlayer(familyUnitId: "family-1", graduationYear: 2027, userId: "athlete-1"),
      FamilyPlayer(familyUnitId: "family-2", graduationYear: 2030, userId: "athlete-2")
    ]
    let kept = scope(family: "family-2", athlete: "athlete-2")
    let departed = scope(family: "family-2", athlete: "athlete-gone")
    seed(kept, departed)

    await sut.loadFamilyData()

    XCTAssertEqual(sut.familyUnitId, "family-1")
    XCTAssertEqual(stored(departed), [])
    XCTAssertEqual(stored(kept), ["summary", "overview"])
  }

  func testSwitchingFamilyDropsThatFamilysDepartedAthlete() async {
    service.stubbedMemberships = [
      member(parentId, "parent", family: "family-1"), member(parentId, "parent", family: "family-2")
    ]
    service.familyPlayersStub = [
      FamilyPlayer(familyUnitId: "family-1", graduationYear: 2027, userId: "athlete-1"),
      FamilyPlayer(familyUnitId: "family-2", graduationYear: 2030, userId: "athlete-2")
    ]
    await sut.loadFamilyData()
    let departed = scope(family: "family-2", athlete: "athlete-2")
    seed(departed)
    service.membersByFamilyUnitId["family-2"] = [member(parentId, "parent", family: "family-2")]

    await sut.switchFamily(to: "family-2")

    XCTAssertEqual(stored(departed), [])
  }
}
