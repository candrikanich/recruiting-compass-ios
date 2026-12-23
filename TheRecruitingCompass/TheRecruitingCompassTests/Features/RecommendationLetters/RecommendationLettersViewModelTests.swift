import XCTest
@testable import TheRecruitingCompass

@MainActor
final class RecommendationLettersViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let service = MockRecommendationLettersService()
  private let auth = MockAuthManager()
  private var families: FamilyManager!

  override func setUp() async throws {
    signIn(as: "player-1", role: "player")
  }

  private func signIn(as userId: String, role: String, family: String = "fam-1") {
    auth.setMockUser(User(
      id: userId, email: "t@example.com", emailConfirmedAt: nil, createdAt: "2026-01-01T00:00:00Z",
      updatedAt: "2026-01-01T00:00:00Z", role: role == "parent" ? .parent : .player))
    families = FamilyManager(familyService: MockFamilyService(), authManager: auth)
    families.currentMember = member(userId, role, family)
    families.familyMembers = [families.currentMember!]
  }

  private func member(_ userId: String, _ role: String, _ family: String) -> FamilyMember {
    FamilyMember(id: "m-\(userId)", userId: userId, familyUnitId: family, role: role, addedAt: nil, user: nil)
  }

  private func makeVM() -> RecommendationLettersViewModel {
    RecommendationLettersViewModel(service: service, familyManager: families, authManager: auth)
  }

  private func draft(_ name: String) -> RecommendationLetterDraft {
    var draft = RecommendationLetterDraft()
    draft.writerName = name
    return draft
  }

  func test_load_listsUnrequestedFirstThenNewest() async {
    service.lettersByFamily["fam-1"] = [
      .mock(id: "old", requested: "2026-01-01"), .mock(id: "new", requested: "2026-12-01"), .mock(id: "none")
    ]
    let vm = makeVM()
    XCTAssertTrue(vm.showsSkeleton)
    await vm.load()
    XCTAssertEqual(vm.letters.map(\.id), ["none", "new", "old"])
    XCTAssertFalse(vm.showsSkeleton)
  }

  func test_failedLoad_keepsLettersAlreadyShown() async {
    service.lettersByFamily["fam-1"] = [.mock()]
    let vm = makeVM()
    await vm.load()
    service.error = URLError(.notConnectedToInternet)
    await vm.load()
    XCTAssertTrue(vm.loadFailed)
    XCTAssertEqual(vm.letters.count, 1)
  }

  func test_refreshCancelledAfterAFailedFirstLoad_stillFinishes() async {
    let vm = makeVM()
    service.error = URLError(.notConnectedToInternet)
    await vm.load()
    let gate = AsyncGate()
    service.fetchGate = gate
    let pull = Task { await vm.refresh() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    pull.cancel()
    gate.open()
    await pull.value
    XCTAssertFalse(vm.showsSkeleton)
    XCTAssertTrue(vm.loadFailed)
  }

  func test_familySwitch_dropsAnOlderLoadThatFinishesLate() async {
    service.lettersByFamily = ["fam-1": [.mock(id: "first")], "fam-2": [.mock(id: "second", familyUnitId: "fam-2")]]
    let vm = makeVM()
    let gate = AsyncGate()
    service.fetchGate = gate
    let slow = Task { await vm.load() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    service.fetchGate = nil
    families.currentMember = member("player-1", "player", "fam-2")
    await vm.load()
    gate.open()
    await slow.value
    XCTAssertEqual(vm.letters.map(\.id), ["second"])
  }

  func test_filters() async {
    service.lettersByFamily["fam-1"] = [
      .mock(id: "late", due: "2020-01-01"), .mock(id: "done", status: .received, due: "2020-01-01"), .mock(id: "open")
    ]
    let vm = makeVM()
    await vm.load()
    vm.deadlineFilter = .overdue
    XCTAssertEqual(vm.visibleLetters.map(\.id), ["late"])
    vm.statusFilter = .received
    XCTAssertTrue(vm.visibleLetters.isEmpty)
    vm.clearFilters()
    XCTAssertEqual(vm.visibleLetters.count, 3)
  }

  func test_add_savesForTheSignedInPlayerAndClosesTheForm() async throws {
    let vm = makeVM()
    await vm.load()
    vm.add()
    let form = try XCTUnwrap(vm.form)
    let failure = await vm.save(draft("Coach Lee"), in: form)
    XCTAssertNil(failure)
    XCTAssertNil(vm.form)
    XCTAssertEqual(service.created.first?.owner, .init(userId: "player-1", familyUnitId: "fam-1"))
    XCTAssertEqual(vm.letters.map(\.writerName), ["Coach Lee"])
  }

  func test_aParentsLetterBelongsToTheAthlete() async throws {
    signIn(as: "parent-1", role: "parent")
    families.familyMembers.append(member("athlete-1", "player", "fam-1"))
    families.selectedAthleteId = families.familyMembers.last?.id
    XCTAssertEqual(families.selectedAthlete?.userId, "athlete-1")
    let vm = makeVM()
    vm.add()
    _ = await vm.save(draft("Coach Lee"), in: try XCTUnwrap(vm.form))
    XCTAssertEqual(service.created.first?.owner?.userId, "athlete-1")
  }

  func test_failedSave_saysSoAndKeepsTheFormOpen() async throws {
    let vm = makeVM()
    await vm.load()
    vm.add()
    service.error = URLError(.timedOut)
    let failure = await vm.save(draft("Coach Lee"), in: try XCTUnwrap(vm.form))
    XCTAssertNotNil(failure)
    XCTAssertNotNil(vm.form)
    XCTAssertTrue(vm.letters.isEmpty)
  }

  func test_edit_replacesTheLetter() async throws {
    service.lettersByFamily["fam-1"] = [.mock(id: "a"), .mock(id: "b", name: "Other")]
    let vm = makeVM()
    await vm.load()
    vm.edit(vm.letters[0])
    let edited = vm.letters[0].id
    _ = await vm.save(draft("Renamed"), in: try XCTUnwrap(vm.form))
    XCTAssertEqual(service.updated.first?.id, edited)
    XCTAssertNil(service.updated.first?.payload.owner)
    XCTAssertEqual(vm.letters.count, 2)
    XCTAssertTrue(vm.letters.contains { $0.writerName == "Renamed" })
  }

  func test_delete_removesTheLetter_andAFailureKeepsIt() async {
    service.lettersByFamily["fam-1"] = [.mock(id: "a"), .mock(id: "b")]
    let vm = makeVM()
    await vm.load()
    await vm.delete(vm.letters[0])
    XCTAssertEqual(vm.letters.count, 1)
    service.error = NothingChangedError()
    await vm.delete(vm.letters[0])
    XCTAssertEqual(vm.letters.count, 1)
    XCTAssertNotNil(vm.deleteError)
  }

  func test_readOnlyPlan_blocksEveryChange() async {
    let vm = makeVM()
    vm.writeGate.isReadOnly = { true }
    for action in [{ vm.add() }, { vm.edit(.mock()) }, { vm.requestDelete(.mock()) }] {
      vm.writeGate.isShowingNotice = false
      action()
      XCTAssertTrue(vm.writeGate.isShowingNotice)
    }
    XCTAssertNil(vm.form)
    XCTAssertNil(vm.letterToDelete)
  }
}
