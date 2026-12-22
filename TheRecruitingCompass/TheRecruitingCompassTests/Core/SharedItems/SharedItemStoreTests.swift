import XCTest
@testable import TheRecruitingCompass

final class SharedItemStoreTests: XCTestCase {
  private var directory: URL!
  private var store: SharedItemStore!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory.appending(path: "SharedItemStoreTests-\(UUID().uuidString)")
    store = SharedItemStore(directory: directory)
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
  }

  private func makePDF(_ contents: String = "pdf") throws -> URL {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    try Data(contents.utf8).write(to: file)
    addTeardownBlock { try? FileManager.default.removeItem(at: file) }
    return file
  }

  private func storedFolderCount() throws -> Int {
    let folder = directory.appending(path: "SharedItems")
    return (try? FileManager.default.contentsOfDirectory(atPath: folder.path).count) ?? 0
  }

  func test_add_isReadBackForTheOwner() throws {
    store.setOwner("user-a")
    let url = try XCTUnwrap(URL(string: "https://example.com/camp?id=1&sport=2"))
    let saved = try store.add(kind: .event, title: "Winter Camp", url: url)

    let items = store.items()
    XCTAssertEqual(items, [saved])
    XCTAssertEqual(items.first?.ownerId, "user-a")
    XCTAssertEqual(items.first?.kind, .event)
    XCTAssertEqual(items.first?.title, "Winter Camp")
    XCTAssertEqual(items.first?.url, url)
  }

  func test_page_isReadBack_andDeletedWithItsItem() throws {
    store.setOwner("user-a")
    let page = SharedPage(title: "Camps", headings: ["Winter Camp"], text: "Date: January 23, 2027")
    let saved = try store.add(kind: .event, title: "Camps", page: page)
    XCTAssertEqual(try store.page(for: saved), page)

    try store.remove(saved)
    XCTAssertNil(try store.page(for: saved))
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_page_isNilForABareLink() throws {
    store.setOwner("user-a")
    XCTAssertNil(try store.page(for: store.add(kind: .event, title: "Camp")))
  }

  func test_items_areNewestFirst() throws {
    store.setOwner("user-a")
    try store.add(kind: .event, title: "Older", createdAt: Date(timeIntervalSince1970: 100))
    try store.add(kind: .video, title: "Newest", createdAt: Date(timeIntervalSince1970: 300))
    try store.add(kind: .event, title: "Middle", createdAt: Date(timeIntervalSince1970: 200))
    XCTAssertEqual(store.items().map(\.title), ["Newest", "Middle", "Older"])
  }

  func test_add_signedOut_savesNothing() throws {
    XCTAssertThrowsError(try store.add(kind: .event, title: "Camp")) {
      XCTAssertEqual($0 as? SharedItemStore.StoreError, .signedOut)
    }
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_add_withoutSharedFolder_throwsInsteadOfPretendingToSave() {
    XCTAssertThrowsError(try SharedItemStore(directory: nil).add(kind: .event, title: "Camp")) {
      XCTAssertEqual($0 as? SharedItemStore.StoreError, .unavailable)
    }
  }

  func test_add_copiesTheFileAndKeepsTheOriginal() throws {
    store.setOwner("user-a")
    let pdf = try makePDF("transcript")
    let item = try store.add(kind: .document, title: "Transcript", file: pdf)

    let copy = try XCTUnwrap(store.fileURL(for: item))
    XCTAssertEqual(try Data(contentsOf: copy), Data("transcript".utf8))
    XCTAssertEqual(copy.lastPathComponent, pdf.lastPathComponent)
    XCTAssertTrue(FileManager.default.fileExists(atPath: pdf.path))
  }

  func test_add_missingFile_leavesNothingBehind() throws {
    store.setOwner("user-a")
    XCTAssertThrowsError(try store.add(kind: .document, title: "Gone", file: URL(filePath: "/nope/gone.pdf")))
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_remove_deletesOnlyThatItemAndItsFile() throws {
    store.setOwner("user-a")
    let document = try store.add(kind: .document, title: "Transcript", file: makePDF())
    let video = try store.add(kind: .video, title: "Film")
    let copy = try XCTUnwrap(store.fileURL(for: document))

    try store.remove(document)

    XCTAssertEqual(store.items(), [video])
    XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
  }

  func test_remove_twice_isNotAnError() throws {
    store.setOwner("user-a")
    let item = try store.add(kind: .video, title: "Film")
    try store.remove(item)
    XCTAssertNoThrow(try store.remove(item))
  }

  // MARK: Accounts

  func test_signedOut_showsNoItems() throws {
    store.setOwner("user-a")
    try store.add(kind: .event, title: "Camp")
    store.setOwner(nil)
    XCTAssertEqual(store.items(), [])
  }

  /// A session that fails to restore at launch never reaches the sign-out cleanup.
  func test_anotherUserSigningIn_deletesThePreviousUsersItemsAndFiles() throws {
    store.setOwner("user-a")
    let theirs = try store.add(kind: .document, title: "Private transcript", file: makePDF())
    let theirFile = try XCTUnwrap(store.fileURL(for: theirs))
    store.setOwner(nil)

    store.setOwner("user-b")

    XCTAssertEqual(store.items(), [])
    XCTAssertFalse(FileManager.default.fileExists(atPath: theirFile.path))
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [])
  }

  func test_sameUserSigningBackIn_keepsTheirItems() throws {
    store.setOwner("user-a")
    let item = try store.add(kind: .event, title: "Camp")
    store.setOwner(nil)
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [item])
  }

  /// The extension can finish a slow PDF copy for the last user after the next one's sign-in cleanup has run.
  func test_itemArrivingLateForAnotherUser_isNeverListed() throws {
    store.setOwner("user-a")
    let late = try store.add(kind: .document, title: "Private transcript")
    let folder = directory.appending(path: "SharedItems/\(late.id.uuidString)")
    let aside = directory.appending(path: "aside")
    try FileManager.default.moveItem(at: folder, to: aside)
    store.setOwner("user-b")
    try FileManager.default.moveItem(at: aside, to: folder)
    XCTAssertEqual(store.items(), [])
  }

  func test_sameUserWithUppercaseID_keepsTheirItems() throws {
    store.setOwner("abc-1")
    let item = try store.add(kind: .event, title: "Camp")
    store.setOwner("ABC-1")
    XCTAssertEqual(store.items(), [item])
    store.setOwner("abc-1")
    XCTAssertEqual(store.items(), [item])
  }

  func test_signIn_keepsAnItemItCannotReadRightNow() throws {
    let folder = directory.appending(path: "SharedItems/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    store.setOwner("user-a")
    XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
  }

  func test_signIn_deletesACorruptItem_whichCouldBeAnyones() throws {
    let folder = directory.appending(path: "SharedItems/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: folder.appending(path: "item.json"))
    store.setOwner("user-a")
    XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
  }

  func test_removeAll_deletesItemsAndForgetsTheOwner() throws {
    store.setOwner("user-a")
    try store.add(kind: .event, title: "Camp")
    try store.removeAll()
    XCTAssertEqual(try storedFolderCount(), 0)
    XCTAssertNil(store.ownerId)
  }

  func test_unreadableItem_doesNotHideTheOthers() throws {
    store.setOwner("user-a")
    let good = try store.add(kind: .event, title: "Camp")
    let bad = directory.appending(path: "SharedItems/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: bad, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: bad.appending(path: "item.json"))
    XCTAssertEqual(store.items(), [good])
  }
}
