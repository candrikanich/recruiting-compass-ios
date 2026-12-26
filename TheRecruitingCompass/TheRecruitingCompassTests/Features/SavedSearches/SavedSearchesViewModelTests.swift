import XCTest
@testable import TheRecruitingCompass

private actor FakeSavedSearchesRepository: SavedSearchesRepository {
  var rows: [SavedSearch]
  var listError: SavedSearchesError?
  var writeError: SavedSearchesError?
  private(set) var created: [SavedSearchDraft] = []
  private(set) var deletedIds: [String] = []
  private(set) var usedIds: [String] = []

  init(rows: [SavedSearch] = []) { self.rows = rows }

  func setListError(_ error: SavedSearchesError?) { listError = error }
  func setWriteError(_ error: SavedSearchesError?) { writeError = error }
  func setRows(_ newRows: [SavedSearch]) { rows = newRows }

  func list() async throws -> [SavedSearch] {
    if let listError { throw listError }
    return rows
  }

  func create(_ draft: SavedSearchDraft) async throws -> SavedSearch {
    if let writeError { throw writeError }
    created.append(draft)
    let row = SavedSearch(
      id: "new-\(created.count)", userId: "u", familyUnitId: "f", name: draft.name,
      description: draft.description, query: draft.query, searchType: draft.searchType, filters: draft.filters
    )
    rows.insert(row, at: 0)
    return row
  }

  func delete(id: String) async throws {
    if let writeError { throw writeError }
    deletedIds.append(id)
    rows.removeAll { $0.id == id }
  }

  func setFavorite(id: String, isFavorite: Bool) async throws -> SavedSearch {
    if let writeError { throw writeError }
    guard let index = rows.firstIndex(where: { $0.id == id }) else { throw SavedSearchesError.updateFailed }
    let old = rows[index]
    rows[index] = SavedSearch(
      id: old.id, userId: old.userId, familyUnitId: old.familyUnitId, name: old.name, description: old.description,
      query: old.query, searchType: old.searchType, filters: old.filters, isFavorite: isFavorite, useCount: old.useCount
    )
    return rows[index]
  }

  func recordUse(id: String) async throws -> SavedSearch {
    if let writeError { throw writeError }
    usedIds.append(id)
    guard let index = rows.firstIndex(where: { $0.id == id }) else { throw SavedSearchesError.updateFailed }
    let old = rows[index]
    rows[index] = SavedSearch(
      id: old.id, userId: old.userId, familyUnitId: old.familyUnitId, name: old.name, description: old.description,
      query: old.query, searchType: old.searchType, filters: old.filters, isFavorite: old.isFavorite,
      useCount: old.useCount + 1
    )
    return rows[index]
  }
}

/// `list()` waits until the test opens the gate, so a test can look at the view model mid-reload.
private actor GatedSavedSearchesRepository: SavedSearchesRepository {
  var rows: [SavedSearch] = []
  private var isGateClosed = false
  private var waiter: CheckedContinuation<Void, Never>?

  func setRows(_ newRows: [SavedSearch]) { rows = newRows }
  func closeGate() { isGateClosed = true }
  func openGate() {
    isGateClosed = false
    waiter?.resume()
    waiter = nil
  }
  var isWaiting: Bool { waiter != nil }

  func list() async throws -> [SavedSearch] {
    if isGateClosed { await withCheckedContinuation { waiter = $0 } }
    return rows
  }
  func create(_ draft: SavedSearchDraft) async throws -> SavedSearch { throw SavedSearchesError.saveFailed }
  func delete(id: String) async throws { throw SavedSearchesError.deleteFailed }
  func setFavorite(id: String, isFavorite: Bool) async throws -> SavedSearch { throw SavedSearchesError.updateFailed }
  func recordUse(id: String) async throws -> SavedSearch { throw SavedSearchesError.updateFailed }
}

@MainActor
final class SavedSearchesViewModelTests: XCTestCase {
  nonisolated deinit {}

  private var defaults: UserDefaults!
  private var suiteName: String!

  override func setUp() {
    super.setUp()
    suiteName = "SavedSearchesViewModelTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    super.tearDown()
  }

  private func row(
    _ id: String, _ type: SavedSearchType = .schools, favorite: Bool = false, name: String? = nil
  ) -> SavedSearch {
    SavedSearch(id: id, userId: "u", familyUnitId: "f", name: name ?? "Search \(id)", searchType: type, isFavorite: favorite)
  }

  private func makeViewModel(
    _ list: RecentSearchList = .schools, repository: FakeSavedSearchesRepository
  ) -> SavedSearchesViewModel {
    SavedSearchesViewModel(list: list, repository: repository, recents: RecentSearchesStore(defaults: defaults))
  }

  // MARK: - Loading

  func testLoadShowsOnlyThisListsSearchesAndTheCrossEntityOnesFavoritesFirst() async {
    let repository = FakeSavedSearchesRepository(rows: [
      row("a"), row("b", .coaches), row("c", .interactions), row("d", .metrics), row("e", .all),
      row("f", favorite: true), row("g", .unknown("future"))
    ])
    let viewModel = makeViewModel(repository: repository)
    XCTAssertEqual(viewModel.phase, .loading)

    await viewModel.load()

    XCTAssertEqual(viewModel.phase, .loaded)
    XCTAssertEqual(viewModel.searches.map(\.id), ["f", "a", "e"])
  }

  func testCoachesListNeverShowsSchoolsSearches() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a"), row("b", .coaches)])
    let viewModel = makeViewModel(.coaches, repository: repository)

    await viewModel.load()

    XCTAssertEqual(viewModel.searches.map(\.id), ["b"])
  }

  func testLoadFailureShowsWebsSentenceAndNoStaleRows() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()
    await repository.setListError(.loadFailed)

    await viewModel.load()

    XCTAssertEqual(viewModel.phase, .failed("Couldn't load your saved searches. Try again in a moment."))
    XCTAssertEqual(viewModel.searches, [])
  }

  func testFamilySwitchDropsTheOldFamilysRowsBeforeReloading() async {
    let repository = FakeSavedSearchesRepository(rows: [row("family-a-row")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()
    await repository.setRows([row("family-b-row")])

    await viewModel.familyDidChange()

    XCTAssertEqual(viewModel.searches.map(\.id), ["family-b-row"])
  }

  func testFamilySwitchHidesTheOldFamilysRowsWhileTheReloadIsInFlight() async {
    let repository = GatedSavedSearchesRepository()
    await repository.setRows([row("family-a-row")])
    let viewModel = SavedSearchesViewModel(
      list: .schools, repository: repository, recents: RecentSearchesStore(defaults: defaults)
    )
    await viewModel.load()
    XCTAssertEqual(viewModel.searches.map(\.id), ["family-a-row"])
    await repository.setRows([row("family-b-row")])
    await repository.closeGate()

    let reload = Task { await viewModel.familyDidChange() }
    for _ in 0..<500 where !(await repository.isWaiting) { await Task.yield() }
    let isWaiting = await repository.isWaiting
    XCTAssertTrue(isWaiting, "the reload should be in flight")

    XCTAssertEqual(viewModel.searches, [], "rows of the family just left must not stay tappable")
    XCTAssertEqual(viewModel.phase, .loading)

    await repository.openGate()
    await reload.value
    XCTAssertEqual(viewModel.searches.map(\.id), ["family-b-row"])
  }

  // MARK: - Save

  func testSaveStoresTheTextAndTheListsFiltersUnderTheListsType() async {
    let repository = FakeSavedSearchesRepository()
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()
    let filters = SavedSearchFilters(schools: .init(division: "D1", state: "OH"))

    let saved = await viewModel.save(name: "  Ohio D1  ", description: "  ", query: "state", filters: filters)

    XCTAssertTrue(saved)
    let created = await repository.created
    XCTAssertEqual(created, [SavedSearchDraft(
      name: "Ohio D1", description: nil, query: "state", searchType: .schools, filters: filters
    )])
    XCTAssertEqual(viewModel.searches.map(\.name), ["Ohio D1"])
  }

  func testCoachesSaveUsesTheCoachesType() async {
    let repository = FakeSavedSearchesRepository()
    let viewModel = makeViewModel(.coaches, repository: repository)

    _ = await viewModel.save(name: "Smith", description: "Head coaches", query: "smith", filters: SavedSearchFilters(coaches: .init()))

    let created = await repository.created
    XCTAssertEqual(created.first?.searchType, .coaches)
    XCTAssertEqual(created.first?.description, "Head coaches")
  }

  func testBlankNameIsRefusedWithoutCallingTheServer() async {
    let repository = FakeSavedSearchesRepository()
    let viewModel = makeViewModel(repository: repository)

    let saved = await viewModel.save(name: "   ", description: nil, query: "x", filters: SavedSearchFilters())

    XCTAssertFalse(saved)
    XCTAssertEqual(viewModel.saveError, "Give this search a name.")
    let created = await repository.created
    XCTAssertEqual(created, [])
  }

  func testSaveFailureKeepsTheErrorForTheDialogAndAddsNothing() async {
    let repository = FakeSavedSearchesRepository()
    await repository.setWriteError(.saveFailed)
    let viewModel = makeViewModel(repository: repository)

    let saved = await viewModel.save(name: "Ohio", description: nil, query: "oh", filters: SavedSearchFilters())

    XCTAssertFalse(saved)
    XCTAssertEqual(viewModel.saveError, "Couldn't save that search. Try again in a moment.")
    XCTAssertEqual(viewModel.searches, [])
  }

  // MARK: - Apply, favorite, delete

  func testApplyBumpsTheUseCountAndReturnsTheSearchToRestore() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()

    await viewModel.recordUse(viewModel.searches[0])

    let used = await repository.usedIds
    XCTAssertEqual(used, ["a"])
    XCTAssertEqual(viewModel.searches.first?.useCount, 1)
    XCTAssertNil(viewModel.actionError)
  }

  func testFailedUseBumpNeverBlocksApplyingAndShowsNothing() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()
    await repository.setWriteError(.updateFailed)

    await viewModel.recordUse(viewModel.searches[0])

    XCTAssertNil(viewModel.actionError)
    XCTAssertEqual(viewModel.searches.first?.useCount, 0)
  }

  func testFavoriteTogglesAndMovesTheSearchToTheTop() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a"), row("b")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()

    await viewModel.toggleFavorite(viewModel.searches[1])

    XCTAssertEqual(viewModel.searches.map(\.id), ["b", "a"])
    XCTAssertEqual(viewModel.searches.first?.isFavorite, true)

    await viewModel.toggleFavorite(viewModel.searches[0])
    XCTAssertEqual(viewModel.searches.map(\.id), ["b", "a"])
    XCTAssertEqual(viewModel.searches.first?.isFavorite, false)
  }

  func testDeleteRemovesTheRow() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a"), row("b")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()

    await viewModel.delete(viewModel.searches[0])

    XCTAssertEqual(viewModel.searches.map(\.id), ["b"])
    let deleted = await repository.deletedIds
    XCTAssertEqual(deleted, ["a"])
  }

  func testFailedDeleteKeepsTheRowAndShowsTheSentence() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()
    await repository.setWriteError(.deleteFailed)

    await viewModel.delete(viewModel.searches[0])

    XCTAssertEqual(viewModel.searches.map(\.id), ["a"])
    XCTAssertEqual(viewModel.actionError, "Couldn't delete that search. Try again in a moment.")
  }

  func testFailedFavoriteKeepsTheRowAsItWasAndShowsTheSentence() async {
    let repository = FakeSavedSearchesRepository(rows: [row("a")])
    let viewModel = makeViewModel(repository: repository)
    await viewModel.load()
    await repository.setWriteError(.updateFailed)

    await viewModel.toggleFavorite(viewModel.searches[0])

    XCTAssertEqual(viewModel.searches.first?.isFavorite, false)
    XCTAssertEqual(viewModel.actionError, "Couldn't update that search. Try again in a moment.")
  }

  // MARK: - Recents

  func testRecentsAreTheLastTenForThisListOnly() {
    let store = RecentSearchesStore(defaults: defaults)
    for number in 1...12 { store.record("school \(number)", for: .schools) }
    store.record("coach", for: .coaches)
    let viewModel = makeViewModel(repository: FakeSavedSearchesRepository())

    XCTAssertEqual(viewModel.recents.count, 10)
    XCTAssertEqual(viewModel.recents.first, "school 12")
    XCTAssertFalse(viewModel.recents.contains("coach"))
  }

  func testRecordRecentShowsImmediatelyAndClearEmptiesIt() {
    let viewModel = makeViewModel(repository: FakeSavedSearchesRepository())

    viewModel.recordRecent("ohio")
    XCTAssertEqual(viewModel.recents, ["ohio"])

    viewModel.clearRecents()
    XCTAssertEqual(viewModel.recents, [])
    XCTAssertEqual(RecentSearchesStore(defaults: defaults).recents(for: .schools), [])
  }

  func testCoachesViewModelReadsRecordsAndClearsOnlyCoachesRecents() {
    let store = RecentSearchesStore(defaults: defaults)
    store.record("school text", for: .schools)
    let viewModel = makeViewModel(.coaches, repository: FakeSavedSearchesRepository())
    XCTAssertEqual(viewModel.recents, [], "a Schools recent must not show on Coaches")

    viewModel.recordRecent("smith")
    XCTAssertEqual(viewModel.recents, ["smith"])
    XCTAssertEqual(store.recents(for: .coaches), ["smith"])
    XCTAssertEqual(store.recents(for: .schools), ["school text"])

    viewModel.clearRecents()
    XCTAssertEqual(store.recents(for: .coaches), [])
    XCTAssertEqual(store.recents(for: .schools), ["school text"], "clearing Coaches must leave Schools alone")
  }

  func testRecordRecentIgnoresBlankText() {
    let viewModel = makeViewModel(repository: FakeSavedSearchesRepository())
    viewModel.recordRecent("   ")
    XCTAssertEqual(viewModel.recents, [])
  }
}
