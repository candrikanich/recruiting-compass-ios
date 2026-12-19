import XCTest
@testable import TheRecruitingCompass

@MainActor
final class GlobalSearchViewModelTests: XCTestCase {
  private var defaults: UserDefaults!
  private let context = SearchContext(familyUnitId: "fam", eventsUserId: "athlete")

  override func setUp() {
    super.setUp()
    defaults = UserDefaults(suiteName: "GlobalSearchViewModelTests")
    defaults.removePersistentDomain(forName: "GlobalSearchViewModelTests")
  }

  nonisolated deinit {}

  private func makeViewModel(_ service: MockGlobalSearch) -> GlobalSearchViewModel {
    let viewModel = GlobalSearchViewModel(
      service: service, recentsStore: RecentSearchesStore(defaults: defaults), debounce: .zero)
    viewModel.updateContext(context)
    return viewModel
  }

  func testBlankQueryStaysIdleWithoutCallingTheServer() async {
    let service = MockGlobalSearch()
    let viewModel = makeViewModel(service)
    viewModel.query = " ,() "
    viewModel.scheduleSearch()
    await viewModel.settle()
    XCTAssertEqual(viewModel.state, .idle)
    let calls = await service.calls
    XCTAssertTrue(calls.isEmpty)
  }

  func testNoFamilyStaysIdle() async {
    let viewModel = makeViewModel(MockGlobalSearch())
    viewModel.updateContext(nil)
    viewModel.query = "ohio"
    viewModel.scheduleSearch()
    await viewModel.settle()
    XCTAssertEqual(viewModel.state, .idle)
  }

  func testAllScopeSearchesEveryTypeWithTheFamilyContext() async {
    let service = MockGlobalSearch()
    let viewModel = makeViewModel(service)
    viewModel.query = "ohio"
    viewModel.scheduleSearch()
    await viewModel.settle()
    let calls = await service.calls
    XCTAssertEqual(Set(calls.map(\.type)), Set(SearchResultType.allCases))
    XCTAssertTrue(calls.allSatisfy { $0.context == context && $0.text == "ohio" })
  }

  func testScopeLimitsTheSearchToOneType() async {
    let service = MockGlobalSearch()
    let viewModel = makeViewModel(service)
    viewModel.scope = .only(.coaches)
    viewModel.query = "smith"
    viewModel.scheduleSearch(debounced: false)
    await viewModel.settle()
    let calls = await service.calls
    XCTAssertEqual(calls.map(\.type), [.coaches])
  }

  func testAFailedTypeIsReportedNotEmpty() async {
    let service = MockGlobalSearch(failing: [.coaches])
    let viewModel = makeViewModel(service)
    viewModel.query = "ohio"
    viewModel.scheduleSearch()
    await viewModel.settle()
    guard case .loaded(let results) = viewModel.state else { return XCTFail("expected results") }
    XCTAssertEqual(results.failed, [.coaches])
    XCTAssertNil(results.hits[.coaches])
    XCTAssertEqual(results.hits[.schools]?.first?.title, "ohio")
  }

  func testAnOlderSlowResponseNeverOverwritesANewerSearch() async throws {
    let service = MockGlobalSearch(slowText: "slow")
    let viewModel = makeViewModel(service)
    viewModel.scope = .only(.schools)
    viewModel.query = "slow"
    viewModel.scheduleSearch(debounced: false)
    viewModel.query = "fast"
    viewModel.scheduleSearch(debounced: false)
    await viewModel.settle()
    try await Task.sleep(for: .milliseconds(400))
    guard case .loaded(let results) = viewModel.state else { return XCTFail("expected results") }
    XCTAssertEqual(results.hits[.schools]?.first?.title, "fast")
  }

  func testAthleteSwitchReRunsTheSearchForTheNewAthlete() async {
    let service = MockGlobalSearch()
    let viewModel = makeViewModel(service)
    viewModel.scope = .only(.events)
    viewModel.query = "camp"
    viewModel.scheduleSearch(debounced: false)
    await viewModel.settle()
    viewModel.updateContext(SearchContext(familyUnitId: "fam", eventsUserId: "athlete-b"))
    await viewModel.settle()
    let calls = await service.calls
    XCTAssertEqual(calls.map { $0.context.eventsUserId }, ["athlete", "athlete-b"])
  }

  func testRecentsAreRecordedAndCleared() {
    let viewModel = makeViewModel(MockGlobalSearch())
    viewModel.query = "Ohio State"
    viewModel.recordRecent()
    XCTAssertEqual(viewModel.recents, ["Ohio State"])
    viewModel.clearRecents()
    XCTAssertEqual(viewModel.recents, [])
  }
}

private actor MockGlobalSearch: GlobalSearching {
  struct Call: Sendable {
    let type: SearchResultType
    let text: String
    let context: SearchContext
  }

  private(set) var calls: [Call] = []
  private let failing: Set<SearchResultType>
  private let slowText: String?

  init(failing: Set<SearchResultType> = [], slowText: String? = nil) {
    self.failing = failing
    self.slowText = slowText
  }

  func search(_ type: SearchResultType, text: String, context: SearchContext) async throws -> [GlobalSearchHit] {
    calls.append(Call(type: type, text: text, context: context))
    if text == slowText {
      // A network response that ignores cancellation and lands late.
      await withCheckedContinuation { continuation in
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { continuation.resume() }
      }
    }
    if failing.contains(type) { throw URLError(.notConnectedToInternet) }
    return [GlobalSearchHit(type: type, recordId: "1", title: text, subtitle: nil)]
  }
}
