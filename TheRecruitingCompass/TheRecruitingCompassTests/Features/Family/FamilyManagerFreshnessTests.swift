import XCTest
@testable import TheRecruitingCompass

private final class FreshnessClock: @unchecked Sendable {
  var now = Date(timeIntervalSince1970: 1_800_000_000)
}

/// The foreground trigger must not re-read the family seconds after the gate did, and the display-only family
/// labels must not hold the gate open.
@MainActor
final class FamilyManagerFreshnessTests: XCTestCase {
  nonisolated deinit {}
  private var auth: MockAuthManager!
  private var service: MockFamilyService!
  private var inbound: MockInboundDraftsAPIService!
  private var clock: FreshnessClock!
  private var sut: FamilyManager!

  override func setUp() async throws {
    try await super.setUp()
    auth = MockAuthManager()
    service = MockFamilyService()
    inbound = MockInboundDraftsAPIService()
    clock = FreshnessClock()
    let clock = clock!
    sut = FamilyManager(
      familyService: service, authManager: auth, inboundDraftsService: inbound,
      defaults: UserDefaults(suiteName: "FamilyManagerFreshnessTests") ?? .standard, now: { clock.now }
    )
    auth.setMockUser(
      User(
        id: "user-1", email: "u@example.com", emailConfirmedAt: "2024-01-01T00:00:00Z", fullName: nil,
        createdAt: "2024-01-01T00:00:00Z", updatedAt: "2024-01-01T00:00:00Z", role: nil, dateOfBirth: nil
      )
    )
    service.stubbedFamilyUnit = FamilyUnit(
      id: "family-1", createdByUserId: "user-1", familyName: "Test", familyCode: "FAM-1",
      codeGeneratedAt: "2024-01-01T00:00:00Z", createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z", homeLatitude: nil, homeLongitude: nil
    )
    service.stubbedCurrentMember = FamilyMember(
      id: "member-1", userId: "user-1", familyUnitId: "family-1", role: "player",
      addedAt: "2024-01-01T00:00:00Z", user: nil
    )
  }

  func testPassiveLoadInsideTheWindowIsSkipped() async {
    await sut.loadFamilyData()
    clock.now = clock.now.addingTimeInterval(30)

    await sut.loadFamilyData(unlessFresherThan: 60)

    XCTAssertEqual(service.getMembershipsCallCount, 1)
  }

  func testPassiveLoadAfterTheWindowReads() async {
    await sut.loadFamilyData()
    clock.now = clock.now.addingTimeInterval(61)

    await sut.loadFamilyData(unlessFresherThan: 60)

    XCTAssertEqual(service.getMembershipsCallCount, 2)
  }

  func testForceFreshIgnoresTheWindow() async {
    await sut.loadFamilyData()

    await sut.loadFamilyData(forceFresh: true, unlessFresherThan: 60)

    XCTAssertEqual(service.getMembershipsCallCount, 2)
  }

  func testPlainLoadIgnoresTheWindow() async {
    await sut.loadFamilyData()

    await sut.loadFamilyData()

    XCTAssertEqual(service.getMembershipsCallCount, 2)
  }

  func testResetForgetsFreshness() async {
    await sut.loadFamilyData()
    sut.reset()

    await sut.loadFamilyData(unlessFresherThan: 60)

    XCTAssertEqual(service.getMembershipsCallCount, 2)
  }

  func testFamilyLabelsDoNotHoldTheLoadOpen() async {
    let gate = AsyncGate()
    inbound.forwardingAddressGate = gate

    await sut.loadFamilyData()

    XCTAssertEqual(sut.membership, .member)
    XCTAssertTrue(sut.familyLabels.isEmpty)
    gate.open()
  }

  func testFamilyLabelsArriveAfterTheLoadReturns() async throws {
    inbound.addressesToReturn = [
      InboundFamilyAddress(
        familyUnitId: "family-1", familyName: "Smith", familyLabel: "Smith Family", address: "a@inbound.example.com"
      )
    ]

    await sut.loadFamilyData()
    for _ in 0..<500 where sut.familyLabels.isEmpty { await Task.yield() }

    XCTAssertEqual(sut.familyLabels["family-1"], "Smith Family")
  }
}
