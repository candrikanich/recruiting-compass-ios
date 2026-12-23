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

  /// A locked phone refuses to open the file, as a file without read permission does.
  func test_signIn_keepsAnItemItCannotReadRightNow() throws {
    store.setOwner("user-a")
    let item = try store.add(kind: .event, title: "Camp")
    let json = directory.appending(path: "SharedItems/\(item.id.uuidString)/item.json").path
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: json)
    store.setOwner("user-b")
    XCTAssertTrue(FileManager.default.fileExists(atPath: json))
  }

  func test_signIn_deletesWhatAFailedDeleteLeftBehind() throws {
    let folder = directory.appending(path: "SharedItems/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("pdf".utf8).write(to: folder.appending(path: "transcript.pdf"))
    store.setOwner("user-a")
    XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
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

  // MARK: Account deletion

  private let deletionDate = Date(timeIntervalSince1970: 1_800_000_000)

  private var deletionFile: URL { directory.appending(path: "shared-items-account-deletion.json") }

  private func addScheduledForDeletion() throws -> SharedItem {
    store.setOwner("user-a", now: deletionDate)
    let item = try store.add(kind: .document, title: "Transcript", file: makePDF())
    store.setAccountDeletionDate(deletionDate, for: "USER-A")
    return item
  }

  func test_signedOutAfterTheDeletionDate_deletesTheirItemsAndFiles() throws {
    _ = try addScheduledForDeletion()
    store.setOwner(nil, now: deletionDate)
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  /// An expired session signs the user out first, and the date passes while nobody is signed in.
  func test_signedOutBeforeTheDeletionDate_keepsItemsUntilThatDate() throws {
    let item = try addScheduledForDeletion()
    store.setOwner(nil, now: deletionDate.addingTimeInterval(-1))
    XCTAssertEqual(try storedFolderCount(), 1)

    store.setOwner("user-a", now: deletionDate.addingTimeInterval(-1))
    XCTAssertEqual(store.items(), [item])
    store.setOwner(nil, now: deletionDate.addingTimeInterval(-1))

    store.setOwner(nil, now: deletionDate)
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_canceledDeletion_keepsItems() throws {
    let item = try addScheduledForDeletion()
    store.setAccountDeletionDate(nil, for: "user-a")
    store.setOwner(nil, now: deletionDate.addingTimeInterval(1))
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [item])
  }

  /// The server's nightly deletion retries for as long as a step of it fails.
  func test_openedLongAfterTheDeletionDate_stillDeletesOnceSignedOut() throws {
    let item = try addScheduledForDeletion()
    let weekOn = deletionDate.addingTimeInterval(7 * 24 * 60 * 60)
    store.setOwner("user-a", now: weekOn)
    XCTAssertEqual(store.items(), [item])
    store.setOwner(nil, now: weekOn)
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_answerAboutSomeoneNoLongerSignedIn_isIgnored() throws {
    store.setOwner("user-b", now: deletionDate)
    let theirs = try store.add(kind: .event, title: "Camp")
    store.setAccountDeletionDate(deletionDate, for: "user-a")
    store.setOwner(nil, now: deletionDate)
    store.setOwner("user-b", now: deletionDate)
    XCTAssertEqual(store.items(), [theirs])
  }

  func test_itemsFolderUnreadableWhenDue_isDeletedOnALaterLaunch() throws {
    _ = try addScheduledForDeletion()
    let folder = directory.appending(path: "SharedItems").path
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: folder)
    store.setOwner(nil, now: deletionDate)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
    XCTAssertEqual(try storedFolderCount(), 1)

    store.setOwner(nil, now: deletionDate)
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_someoneElseSigningIn_forgetsTheLastPersonsDeletion() throws {
    _ = try addScheduledForDeletion()
    store.setOwner("user-b", now: deletionDate)
    XCTAssertFalse(FileManager.default.fileExists(atPath: deletionFile.path))
  }

  /// Even if the last person's date couldn't be removed when the next one signed in.
  func test_deletionDate_neverAppliesToTheNextPersonsItems() throws {
    _ = try addScheduledForDeletion()
    let leftover = try Data(contentsOf: deletionFile)
    store.setOwner("user-b", now: deletionDate)
    let theirs = try store.add(kind: .event, title: "Camp")
    try leftover.write(to: deletionFile)
    store.setOwner(nil, now: deletionDate)
    store.setOwner("user-b", now: deletionDate)
    XCTAssertEqual(store.items(), [theirs])
  }

  func test_itemUnreadableWhenDue_isDeletedOnALaterLaunch() throws {
    let item = try addScheduledForDeletion()
    let json = directory.appending(path: "SharedItems/\(item.id.uuidString)/item.json").path
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: json)
    store.setOwner(nil, now: deletionDate)
    XCTAssertEqual(try storedFolderCount(), 1)

    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: json)
    store.setOwner(nil, now: deletionDate)
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_failedDelete_isTriedAgainOnALaterLaunch() throws {
    _ = try addScheduledForDeletion()
    let folder = directory.appending(path: "SharedItems").path
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
    store.setOwner(nil, now: deletionDate)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
    XCTAssertEqual(try storedFolderCount(), 1)

    store.setOwner(nil, now: deletionDate)
    XCTAssertEqual(try storedFolderCount(), 0)
  }

  func test_afterDeleting_theAccountIDIsNotKept() throws {
    _ = try addScheduledForDeletion()
    store.setOwner(nil, now: deletionDate)
    XCTAssertFalse(FileManager.default.fileExists(atPath: deletionFile.path))
  }

  func test_accountDeletedWithNothingEverShared_theAccountIDIsNotKept() {
    store.setOwner("user-a", now: deletionDate)
    store.setAccountDeletionDate(deletionDate, for: "user-a")
    store.setOwner(nil, now: deletionDate)
    XCTAssertFalse(FileManager.default.fileExists(atPath: deletionFile.path))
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
