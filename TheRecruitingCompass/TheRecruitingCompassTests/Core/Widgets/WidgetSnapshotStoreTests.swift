import XCTest
@testable import TheRecruitingCompass

final class WidgetSnapshotStoreTests: XCTestCase {
  nonisolated deinit {}
  private var directory: URL!
  private var reloads = 0

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory.appending(path: "widget-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: directory)
  }

  private var store: WidgetSnapshotStore {
    WidgetSnapshotStore(directory: directory, reloadWidgets: { self.reloads += 1 })
  }

  private let nextUp = WidgetSnapshot.nextUp(.init(
    step: .init(
      title: "Email Coach", schoolName: "Ridgeline State", why: "It has been a while", action: "Log interaction",
      link: DeepLinkHandler.url(for: .logInteraction)),
    then: "Add your transcript", viewer: .parent(athleteFirstName: "Sam"),
    updatedAt: Date(timeIntervalSince1970: 1_797_000_000)))

  func test_savedSnapshot_readsBackTheSame_andReloadsWidgets() {
    store.save(nextUp)
    XCTAssertEqual(store.load(), nextUp)
    XCTAssertEqual(reloads, 1)
  }

  func test_signedOut_replacesEverythingThatWasSaved() throws {
    store.save(nextUp)
    store.save(.signedOut)

    XCTAssertEqual(store.load(), .signedOut)
    XCTAssertEqual(reloads, 2)
    let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    XCTAssertEqual(files.count, 1)
    for file in files {
      let text = try String(contentsOf: file, encoding: .utf8)
      for name in ["Coach", "Ridgeline", "Sam", "transcript"] { XCTAssertFalse(text.contains(name), name) }
    }
  }

  func test_clear_removesTheSnapshot_andReloadsWidgets() {
    store.save(nextUp)
    store.clear()
    XCTAssertNil(store.load())
    XCTAssertEqual(reloads, 2)
  }

  func test_leavingAnAthlete_removesTheirSnapshot_butLaunchAndSignOutDoNot() {
    store.save(nextUp)
    store.viewedAthleteChanged(from: nil, isSignedIn: true)
    store.viewedAthleteChanged(from: "athlete-1", isSignedIn: false)
    XCTAssertEqual(store.load(), nextUp)
    store.viewedAthleteChanged(from: "athlete-1", isSignedIn: true)
    XCTAssertNil(store.load())
  }

  func test_clear_withNothingSaved_doesNotReload() {
    store.clear()
    XCTAssertEqual(reloads, 0)
  }

  func test_unreadableFile_loadsAsNothing() throws {
    store.save(nextUp)
    let file = try XCTUnwrap(
      FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
    try Data("{".utf8).write(to: file)
    XCTAssertNil(store.load())
  }

  func test_withoutTheAppGroup_doesNothing() {
    let store = WidgetSnapshotStore(directory: nil, reloadWidgets: { self.reloads += 1 })
    store.save(nextUp)
    store.clear()
    XCTAssertNil(store.load())
    XCTAssertEqual(reloads, 0)
  }
}
