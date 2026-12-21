import Supabase
import XCTest
@testable import TheRecruitingCompass

/// ios#867 part 1: the pre-dashboard family chain is one embedded select (web#2303) behind
/// `FeatureKey.dashboardBootstrapEmbed`; off, or on any failure, the per-table reads answer as before.
@MainActor
final class FamilyBootstrapTests: XCTestCase {
  nonisolated deinit {}

  private var auth: MockAuthManager!
  private var service: MockFamilyService!
  private var bootstrap: MockFamilyBootstrapService!
  private var reported: [Error] = []
  private var sut: FamilyManager!
  private var defaults: UserDefaults!

  override func setUp() async throws {
    try await super.setUp()
    auth = MockAuthManager()
    auth.setMockUser(
      User(
        id: "user-1", email: "u@example.com", emailConfirmedAt: nil, fullName: nil,
        createdAt: "2024-01-01T00:00:00Z", updatedAt: "2024-01-01T00:00:00Z", role: .parent
      )
    )
    service = MockFamilyService()
    bootstrap = MockFamilyBootstrapService()
    reported = []
    defaults = UserDefaults(suiteName: "FamilyBootstrapTests-\(UUID().uuidString)")
    sut = FamilyManager(
      familyService: service, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService(),
      bootstrapService: bootstrap, bootstrapErrorReporter: { [unowned self] in reported.append($0) },
      defaults: defaults
    )
  }

  override func tearDown() async throws {
    sut = nil
    try await super.tearDown()
  }

  // MARK: - Fixtures

  private let signedInUser = FamilyMemberUser(id: "user-1", email: "u@example.com", fullName: "Pat Parent", role: "parent")

  private func member(_ id: String, user: String, family: String, role: String, year: Int? = nil) -> FamilyMember {
    FamilyMember(
      id: id, userId: user, familyUnitId: family, role: role, addedAt: "2024-01-0\(id.count)T00:00:00Z",
      user: FamilyMemberUser(id: user, email: "\(user)@example.com", fullName: "Name \(user)", role: role)
    )
  }

  private func parentMembership(_ id: String, family: String, addedAt: String) -> FamilyMember {
    FamilyMember(
      id: id, userId: "user-1", familyUnitId: family, role: "parent", addedAt: addedAt, user: signedInUser
    )
  }

  private func unit(_ id: String) -> FamilyUnit {
    FamilyUnit(
      id: id, createdByUserId: "user-1", familyName: "Family \(id)", familyCode: "CODE-\(id)",
      codeGeneratedAt: nil, createdAt: nil, updatedAt: nil, homeLatitude: nil, homeLongitude: nil
    )
  }

  /// Two families, newest first: `fam-new` (player graduating 2029) and `fam-old` (player graduating 2027).
  private func stubBothPaths() {
    let mine = [
      parentMembership("m-new", family: "fam-new", addedAt: "2024-06-01"),
      parentMembership("m-old", family: "fam-old", addedAt: "2024-01-01")
    ]
    let newMembers = [mine[0], member("p-new", user: "player-new", family: "fam-new", role: "player")]
    let oldMembers = [mine[1], member("p-old", user: "player-old", family: "fam-old", role: "player")]
    let players = [
      FamilyPlayer(familyUnitId: "fam-new", graduationYear: 2029),
      FamilyPlayer(familyUnitId: "fam-old", graduationYear: 2027)
    ]
    bootstrap.stubbed = FamilyBootstrap(
      memberships: mine, players: players,
      families: [
        "fam-new": .init(unit: unit("fam-new"), members: newMembers),
        "fam-old": .init(unit: unit("fam-old"), members: oldMembers)
      ]
    )
    service.stubbedMemberships = mine
    service.familyPlayersStub = players
    service.unitsById = ["fam-new": unit("fam-new"), "fam-old": unit("fam-old")]
    service.membersByFamilyUnitId = ["fam-new": newMembers, "fam-old": oldMembers]
  }

  private var perTableRequests: Int {
    service.getMembershipsCallCount + service.getFamilyUnitByIdCallCount + service.fetchFamilyMembersCallCount
  }

  // MARK: - Flag on

  func testEnabled_oneBootstrapReadAndNoPerTableReads() async {
    stubBothPaths()
    sut.isBootstrapEmbedEnabled = { true }

    await sut.loadFamilyData()

    XCTAssertEqual(bootstrap.callCount, 1)
    XCTAssertEqual(perTableRequests, 0)
  }

  func testEnabled_picksTheFamilyWhosePlayerGraduatesFirst_fromTheEmbeddedPlayers() async {
    stubBothPaths()
    sut.isBootstrapEmbedEnabled = { true }

    await sut.loadFamilyData()

    XCTAssertEqual(sut.familyUnitId, "fam-old")
    XCTAssertEqual(sut.familyUnit?.id, "fam-old")
    XCTAssertEqual(sut.familyMembers.map(\.id), ["m-old", "p-old"])
    XCTAssertEqual(sut.membership, .member)
  }

  func testEnabled_leavesTheSameStateThePerTableReadsLeave() async {
    stubBothPaths()
    sut.isBootstrapEmbedEnabled = { true }
    await sut.loadFamilyData()

    let perTable = FamilyManager(
      familyService: service, authManager: auth, inboundDraftsService: MockInboundDraftsAPIService(),
      bootstrapService: bootstrap, defaults: UserDefaults(suiteName: "FamilyBootstrapTests-\(UUID().uuidString)")!
    )
    await perTable.loadFamilyData()

    XCTAssertEqual(sut.memberships.map(\.id), perTable.memberships.map(\.id))
    XCTAssertEqual(sut.familyMembers.map(\.id), perTable.familyMembers.map(\.id))
    XCTAssertEqual(sut.familyUnit?.id, perTable.familyUnit?.id)
    XCTAssertEqual(sut.currentMember?.id, perTable.currentMember?.id)
    XCTAssertEqual(sut.selectedAthleteId, perTable.selectedAthleteId)
    XCTAssertEqual(sut.familyUnitId, "fam-old")
  }

  func testEnabled_aSavedFamilyChoiceStillWins() async {
    stubBothPaths()
    defaults.set("fam-new", forKey: "selectedFamilyId.user-1")
    sut.isBootstrapEmbedEnabled = { true }

    await sut.loadFamilyData()

    XCTAssertEqual(sut.familyUnitId, "fam-new")
  }

  func testEnabled_aFamilyTheEmbedDidNotCarryIsReadPerTable() async {
    stubBothPaths()
    let mine = bootstrap.stubbed.memberships
    bootstrap.stubbed = FamilyBootstrap(memberships: mine, players: bootstrap.stubbed.players, families: [:])
    sut.isBootstrapEmbedEnabled = { true }

    await sut.loadFamilyData()

    XCTAssertEqual(sut.familyUnitId, "fam-old")
    XCTAssertEqual(service.getFamilyUnitByIdCallCount, 1)
    XCTAssertEqual(service.fetchFamilyMembersCallCount, 1)
  }

  // MARK: - Flag off

  func testDisabled_isTodaysPathWithNoBootstrapRead() async {
    stubBothPaths()
    sut.isBootstrapEmbedEnabled = { false }

    await sut.loadFamilyData()

    XCTAssertEqual(bootstrap.callCount, 0)
    XCTAssertEqual(service.getMembershipsCallCount, 1)
    XCTAssertEqual(service.getFamilyUnitByIdCallCount, 1)
    XCTAssertEqual(service.fetchFamilyMembersCallCount, 1)
    XCTAssertEqual(sut.familyUnitId, "fam-old")
    XCTAssertTrue(reported.isEmpty)
  }

  func testDefault_isOff() async {
    stubBothPaths()

    await sut.loadFamilyData()

    XCTAssertEqual(bootstrap.callCount, 0)
    XCTAssertEqual(service.getMembershipsCallCount, 1)
  }

  // MARK: - Failure

  func testBootstrapFailure_fallsBackToPerTableReadsAndLoadsTheFamily() async {
    stubBothPaths()
    bootstrap.error = URLError(.notConnectedToInternet)
    sut.isBootstrapEmbedEnabled = { true }

    await sut.loadFamilyData()

    XCTAssertEqual(bootstrap.callCount, 1)
    XCTAssertEqual(service.getMembershipsCallCount, 1)
    XCTAssertEqual(service.fetchFamilyMembersCallCount, 1)
    XCTAssertEqual(sut.familyUnitId, "fam-old")
    XCTAssertEqual(sut.membership, .member)
    XCTAssertEqual(reported.count, 1)
  }

  func testCancelledBootstrap_isNotReportedAsAnOutage() async {
    stubBothPaths()
    bootstrap.error = CancellationError()
    sut.isBootstrapEmbedEnabled = { true }

    await sut.loadFamilyData()

    XCTAssertTrue(reported.isEmpty)
  }

  func testFailureMessage_namesTheFieldPathAndNeverTheValue() {
    let context = DecodingError.Context(
      codingPath: [TestCodingKey("family_members"), TestCodingKey(0), TestCodingKey("family_units")],
      debugDescription: "found secret-family-name-98765"
    )
    let error = DecodingError.typeMismatch(String.self, context)
    let message = CrashReporting.fallbackMessage("family bootstrap embed", error)

    XCTAssertEqual(message, "family bootstrap embed failed: DecodingError at family_members.[0].family_units")
    XCTAssertFalse(message.contains("secret"))
  }

  // MARK: - Wire shape

  /// The embed as PostgREST returns it, with the signed-in parent in two families.
  private let wireJSON = """
  [{
    "id": "user-1", "email": "u@example.com", "full_name": "Pat Parent", "role": "parent",
    "family_members": [
      {"id": "m-new", "user_id": "user-1", "family_unit_id": "fam-new", "role": "parent",
       "added_at": "2024-06-01T00:00:00+00:00",
       "family_units": {
         "id": "fam-new", "created_by_user_id": "user-1", "family_name": "New", "family_code": "N-1",
         "code_generated_at": null, "created_at": "2024-06-01T00:00:00+00:00", "updated_at": null,
         "home_latitude": 41.5, "home_longitude": -81.5,
         "family_members": [
           {"id": "m-new", "user_id": "user-1", "family_unit_id": "fam-new", "role": "parent",
            "added_at": "2024-06-01T00:00:00+00:00",
            "users": {"id": "user-1", "email": "u@example.com", "full_name": "Pat Parent",
                      "role": "parent", "graduation_year": null}},
           {"id": "p-new", "user_id": "player-1", "family_unit_id": "fam-new", "role": "player", "added_at": null,
            "users": {"id": "player-1", "email": "p@example.com", "full_name": "Sam Player",
                      "role": "player", "graduation_year": 2029}}
         ]}},
      {"id": "m-old", "user_id": "user-1", "family_unit_id": "fam-old", "role": "parent",
       "added_at": "2024-01-01T00:00:00+00:00", "family_units": null}
    ]
  }]
  """

  func testRow_shapesMembershipsPlayersUnitAndMembersLikeThePerTableReads() throws {
    let rows = try JSONDecoder().decode([FamilyBootstrapRow].self, from: Data(wireJSON.utf8))

    let result = FamilyBootstrap(row: try XCTUnwrap(rows.first))

    XCTAssertEqual(result.memberships.map(\.familyUnitId), ["fam-new", "fam-old"])
    XCTAssertEqual(result.memberships.first?.user?.email, "u@example.com")
    XCTAssertEqual(result.players, [FamilyPlayer(familyUnitId: "fam-new", graduationYear: 2029)])
    let family = try XCTUnwrap(result.family(id: "fam-new"))
    XCTAssertEqual(family.unit?.familyCode, "N-1")
    XCTAssertEqual(family.unit?.homeLatitude, 41.5)
    XCTAssertEqual(family.members.map(\.id), ["m-new", "p-new"])
    XCTAssertEqual(family.members.last?.user?.fullName, "Sam Player")
    XCTAssertEqual(family.members.last?.user?.role, "player")
    XCTAssertNil(try XCTUnwrap(result.family(id: "fam-old")).unit)
    XCTAssertEqual(try XCTUnwrap(result.family(id: "fam-old")).members.count, 0)
  }

  func testRow_aMissingRequiredFieldNamesThePathAndNotTheValue() throws {
    let broken = wireJSON.replacingOccurrences(of: "\"created_by_user_id\": \"user-1\", ", with: "")

    XCTAssertThrowsError(try JSONDecoder().decode([FamilyBootstrapRow].self, from: Data(broken.utf8))) { error in
      let message = CrashReporting.fallbackMessage("family bootstrap embed", error)
      XCTAssertTrue(message.contains("family_members"), message)
      XCTAssertFalse(message.contains("user-1"), message)
    }
  }

  // MARK: - Request

  private final class Captured: @unchecked Sendable {
    var requests: [URLRequest] = []
  }

  func testRequest_isOneUsersSelectWithTheEmbedAndThePerTableOrders() async throws {
    let captured = Captured()
    StubURLProtocol.handler = { request in
      captured.requests.append(request)
      let response = HTTPURLResponse(
        url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data(self.wireJSON.utf8))
    }
    defer { StubURLProtocol.handler = nil }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let client = SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!, supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    )

    let result = try await FamilyBootstrapService(client: client).fetchBootstrap(userId: "user-1")

    XCTAssertEqual(captured.requests.count, 1)
    let request = try XCTUnwrap(captured.requests.first)
    let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let params = Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    XCTAssertEqual(request.url?.path, "/rest/v1/users")
    XCTAssertEqual(params["id"], "eq.user-1")
    XCTAssertEqual(params["family_members.order"], "added_at.desc.nullslast")
    XCTAssertEqual(params["family_members.family_units.family_members.order"], "added_at.asc.nullslast")
    let select = try XCTUnwrap(params["select"])
    XCTAssertTrue(select.contains("family_units("))
    XCTAssertTrue(select.contains("graduation_year"))
    XCTAssertFalse(select.contains("pending_player_details"), "the embed must not carry the unminimised column")
    XCTAssertEqual(result.memberships.count, 2)
  }

  func testRequest_anEmptyAnswerIsAFailureNotAnEmptyFamily() async throws {
    StubURLProtocol.handler = { request in
      let response = HTTPURLResponse(
        url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"]
      )!
      return (response, Data("[]".utf8))
    }
    defer { StubURLProtocol.handler = nil }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    let client = SupabaseClient(
      supabaseURL: URL(string: "https://example.supabase.co")!, supabaseKey: "anon-key",
      options: SupabaseClientOptions(global: .init(session: URLSession(configuration: config)))
    )

    do {
      _ = try await FamilyBootstrapService(client: client).fetchBootstrap(userId: "user-1")
      XCTFail("an empty users answer must throw so the per-table path decides")
    } catch let error as FamilyBootstrapError {
      XCTAssertEqual(error, .missingUser)
    }
  }
}
