import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SharedItems")

/// Shared items on disk, in the folder the app and its share extension both see. Each item is one folder holding
/// `item.json` and what came with it: a document's file, or a web page's text.
struct SharedItemStore: Sendable {
  enum StoreError: Error, Equatable {
    /// Nobody is signed in, so there is no one to keep the item for.
    case signedOut
    /// There is no shared folder: the App Group entitlement is missing.
    case unavailable
  }

  static let shared = SharedItemStore(directory: AppGroup.directory)

  private let itemsFolder: URL?
  private let ownerFile: URL?
  private let accountDeletionFile: URL?
  private let switchedOffFile: URL?

  init(directory: URL?) {
    itemsFolder = directory?.appending(path: "SharedItems", directoryHint: .isDirectory)
    ownerFile = directory?.appending(path: "shared-items-owner")
    accountDeletionFile = directory?.appending(path: "shared-items-account-deletion.json")
    switchedOffFile = directory?.appending(path: "shared-items-switched-off")
  }

  // MARK: Off switch

  /// The extension can't ask the server, so the app leaves it the last answer about `share_inbox`.
  var acceptsItems: Bool {
    guard let switchedOffFile else { return true }
    return !FileManager.default.fileExists(atPath: switchedOffFile.path)
  }

  func setAcceptsItems(_ accepts: Bool) {
    guard let switchedOffFile, accepts != acceptsItems else { return }
    do {
      if accepts {
        try removeIfPresent(switchedOffFile)
      } else {
        try FileManager.default.createDirectory(
          at: switchedOffFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: switchedOffFile)
      }
    } catch {
      logger.error("Couldn't update the shared items switch: \(error.localizedDescription)")
    }
  }

  // MARK: Owner

  var ownerId: String? {
    guard let ownerFile, let id = try? String(contentsOf: ownerFile, encoding: .utf8), !id.isEmpty else { return nil }
    return id
  }

  /// The app says who is signed in, so the extension can stamp new items. A new owner also deletes everyone else's
  /// items: a sign-out the user didn't choose leaves them on disk.
  func setOwner(_ id: String?, now: Date = .now) {
    guard let ownerFile, let accountDeletionFile else { return }
    let id = id?.lowercased()
    if ownerId != id {
      do {
        // Removed first: if the write fails, saving nothing beats stamping this person's items with the last one's ID.
        try removeIfPresent(ownerFile)
        if let id {
          try FileManager.default.createDirectory(at: ownerFile.deletingLastPathComponent(), withIntermediateDirectories: true)
          try Data(id.utf8).write(to: ownerFile, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
      } catch {
        logger.error("Couldn't update the shared items owner: \(error.localizedDescription)")
      }
    }
    if let id {
      deleteItems { $0 != id }
      if let deletion = accountDeletion(), deletion.ownerId != id { try? removeIfPresent(accountDeletionFile) }
    } else {
      deleteItemsOfDeletedAccount(now: now)
    }
  }

  // MARK: Account deletion

  private struct AccountDeletion: Codable {
    let ownerId: String
    let date: Date
  }

  /// The server deletes an account 30 days after it's asked to, and all this device ever sees is a sign-out like any
  /// other. The date is what tells the two apart. Nil when nothing is scheduled.
  /// Ignored unless `userId` is still the owner: the answer may arrive after someone else has signed in.
  func setAccountDeletionDate(_ date: Date?, for userId: String) {
    guard let accountDeletionFile, let ownerId, ownerId == userId.lowercased() else { return }
    do {
      if let date {
        try JSONEncoder().encode(AccountDeletion(ownerId: ownerId, date: date)).write(
          to: accountDeletionFile, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      } else {
        try removeIfPresent(accountDeletionFile)
      }
    } catch {
      logger.error("Couldn't record the account deletion date: \(error.localizedDescription)")
    }
  }

  var hasAccountDeletionDate: Bool { accountDeletion() != nil }

  private func accountDeletion() -> AccountDeletion? {
    guard let accountDeletionFile, let data = try? Data(contentsOf: accountDeletionFile) else { return nil }
    return try? JSONDecoder().decode(AccountDeletion.self, from: data)
  }

  /// The date stays on disk unless every item went, so the next launch tries again.
  private func deleteItemsOfDeletedAccount(now: Date) {
    guard let accountDeletionFile, let deletion = accountDeletion(), deletion.date <= now else { return }
    guard deleteItems(where: { $0 == deletion.ownerId }) else { return }
    try? removeIfPresent(accountDeletionFile)
  }

  // MARK: Items

  /// The signed-in user's items, newest first.
  func items() -> [SharedItem] {
    guard let ownerId else { return [] }
    return ((try? itemFolders()) ?? [])
      .compactMap { try? read($0) }
      .filter { $0.ownerId == ownerId }
      .sorted { $0.createdAt > $1.createdAt }
  }

  @discardableResult
  func add(
    kind: SharedItem.Kind, title: String, url: URL? = nil, file: URL? = nil, page: SharedPage? = nil, createdAt: Date = .now
  ) throws -> SharedItem {
    guard let itemsFolder else { throw StoreError.unavailable }
    guard let ownerId else { throw StoreError.signedOut }
    let item = SharedItem(
      id: UUID(), ownerId: ownerId, createdAt: createdAt, kind: kind, title: title, url: url,
      fileName: file?.lastPathComponent)

    // Built elsewhere and moved in whole, so the app never lists a half-copied item.
    let files = FileManager.default
    let staging = files.temporaryDirectory.appending(path: item.id.uuidString, directoryHint: .isDirectory)
    try files.createDirectory(at: staging, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: staging) }
    if let file { try files.copyItem(at: file, to: staging.appending(path: file.lastPathComponent)) }
    if let page {
      try JSONEncoder().encode(page).write(
        to: staging.appending(path: Self.pageFile), options: .completeFileProtectionUntilFirstUserAuthentication)
    }
    try JSONEncoder().encode(item).write(
      to: staging.appending(path: Self.itemFile), options: .completeFileProtectionUntilFirstUserAuthentication)
    try files.createDirectory(at: itemsFolder, withIntermediateDirectories: true)
    try files.moveItem(at: staging, to: itemsFolder.appending(path: item.id.uuidString))
    return item
  }

  /// True once per item. The extension can't send usage counts, so the app counts an item when it first sees it.
  func markCounted(_ item: SharedItem) -> Bool {
    guard let itemsFolder else { return false }
    let mark = itemsFolder.appending(path: item.id.uuidString).appending(path: Self.countedFile)
    return (try? Data().write(to: mark, options: .withoutOverwriting)) != nil
  }

  func fileURL(for item: SharedItem) -> URL? {
    guard let itemsFolder, let fileName = item.fileName else { return nil }
    return itemsFolder.appending(path: item.id.uuidString).appending(path: fileName)
  }

  /// Nil when only a link was shared, as most browsers other than Safari do.
  func page(for item: SharedItem) throws -> SharedPage? {
    guard let itemsFolder else { return nil }
    let file = itemsFolder.appending(path: item.id.uuidString).appending(path: Self.pageFile)
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    return try JSONDecoder().decode(SharedPage.self, from: Data(contentsOf: file))
  }

  func remove(_ item: SharedItem) throws {
    guard let itemsFolder else { return }
    try removeIfPresent(itemsFolder.appending(path: item.id.uuidString))
  }

  /// A sign-out the user chose: nobody owns the folder until the next sign-in.
  func removeAll() throws {
    guard let itemsFolder else { return }
    setOwner(nil)
    try removeIfPresent(itemsFolder)
  }

  // MARK: Files

  private static let itemFile = "item.json"
  private static let pageFile = "page.json"
  private static let countedFile = "counted"

  private func itemFolders() throws -> [URL] {
    guard let itemsFolder else { return [] }
    do {
      return try FileManager.default.contentsOfDirectory(at: itemsFolder, includingPropertiesForKeys: nil)
    } catch CocoaError.fileReadNoSuchFile {
      return []
    }
  }

  private func read(_ folder: URL) throws -> SharedItem {
    try JSONDecoder().decode(SharedItem.self, from: Data(contentsOf: folder.appending(path: Self.itemFile)))
  }

  /// False when an item that might match is still on disk.
  @discardableResult
  private func deleteItems(where shouldDelete: (_ ownerId: String) -> Bool) -> Bool {
    guard let folders = try? itemFolders() else { return false }
    var isComplete = true
    for folder in folders {
      do {
        if try !shouldDelete(read(folder).ownerId) { continue }
      } catch is DecodingError {
        // Unreadable for good, and it may be someone else's.
      } catch CocoaError.fileReadNoSuchFile {
        // Items are moved in whole, so this is what a delete that failed partway left. Its file may still be there.
      } catch {
        // Can't be read right now, for example before the first unlock. It stays hidden; a later launch retries.
        isComplete = false
        continue
      }
      do {
        try removeIfPresent(folder)
      } catch {
        logger.error("Couldn't delete a shared item: \(error.localizedDescription)")
        isComplete = false
      }
    }
    return isComplete
  }

  private func removeIfPresent(_ url: URL) throws {
    do {
      try FileManager.default.removeItem(at: url)
    } catch CocoaError.fileNoSuchFile {
      return
    }
  }
}
