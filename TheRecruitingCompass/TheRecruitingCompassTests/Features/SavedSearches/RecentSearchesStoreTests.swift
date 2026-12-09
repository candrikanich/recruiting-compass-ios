import XCTest
@testable import TheRecruitingCompass

final class RecentSearchesStoreTests: XCTestCase {
  nonisolated deinit {}

  private var suiteName = ""
  private var defaults = UserDefaults.standard
  private var store = RecentSearchesStore()

  override func setUp() {
    super.setUp()
    suiteName = "RecentSearchesStoreTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suiteName)!
    store = RecentSearchesStore(defaults: defaults)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suiteName)
    super.tearDown()
  }

  func testKeepsOnlyTheLastTenNewestFirst() {
    for index in 1...12 { store.record("search \(index)", for: .schools) }

    let recents = store.recents(for: .schools)

    XCTAssertEqual(recents.count, 10)
    XCTAssertEqual(recents.first, "search 12")
    XCTAssertEqual(recents.last, "search 3")
  }

  func testListsAreIndependent() {
    store.record("ohio", for: .schools)
    store.record("smith", for: .coaches)

    XCTAssertEqual(store.recents(for: .schools), ["ohio"])
    XCTAssertEqual(store.recents(for: .coaches), ["smith"])
  }

  func testRepeatingASearchMovesItToTheFrontWithoutDuplicating() {
    store.record("ohio", for: .schools)
    store.record("texas", for: .schools)
    store.record("  OHIO ", for: .schools)

    XCTAssertEqual(store.recents(for: .schools), ["OHIO", "texas"])
  }

  func testBlankSearchesAreIgnored() {
    store.record("   ", for: .schools)
    store.record("", for: .schools)

    XCTAssertEqual(store.recents(for: .schools), [])
  }

  func testClearAllEmptiesEveryList() {
    store.record("ohio", for: .schools)
    store.record("smith", for: .coaches)

    store.clearAll()

    XCTAssertEqual(store.recents(for: .schools), [])
    XCTAssertEqual(store.recents(for: .coaches), [])
  }

  func testClearAllLeavesUnrelatedDefaultsAlone() {
    defaults.set("keep", forKey: "somethingElse")
    store.record("ohio", for: .schools)

    store.clearAll()

    XCTAssertEqual(defaults.string(forKey: "somethingElse"), "keep")
  }

  func testClearOneListLeavesTheOther() {
    store.record("ohio", for: .schools)
    store.record("smith", for: .coaches)

    store.clear(.schools)

    XCTAssertEqual(store.recents(for: .schools), [])
    XCTAssertEqual(store.recents(for: .coaches), ["smith"])
  }
}
