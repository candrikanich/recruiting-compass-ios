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

  static let appGroup = "group.com.chrisandrikanich.TheRecruitingCompass"
  static let shared = SharedItemStore(
    directory: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup))

  private let itemsFolder: URL?
  private let ownerFile: URL?

  init(directory: URL?) {
    itemsFolder = directory?.appending(path: "SharedItems", directoryHint: .isDirectory)
    ownerFile = directory?.appending(path: "shared-items-owner")
  }

  // MARK: Owner

  var ownerId: String? {
    guard let ownerFile, let id = try? String(contentsOf: ownerFile, encoding: .utf8), !id.isEmpty else { return nil }
    return id
  }

  /// The app says who is signed in, so the extension can stamp new items. A new owner also deletes everyone else's
  /// items: a session that failed to restore at launch never ran the sign-out cleanup.
  func setOwner(_ id: String?) {
    guard let ownerFile else { return }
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
    if let id { deleteItems(notOwnedBy: id) }
  }

  // MARK: Items

  /// The signed-in user's items, newest first.
  func items() -> [SharedItem] {
    guard let ownerId else { return [] }
    return itemFolders()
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

  /// Sign-out: nobody owns the folder until the next sign-in.
  func removeAll() throws {
    guard let itemsFolder else { return }
    setOwner(nil)
    try removeIfPresent(itemsFolder)
  }

  // MARK: Files

  private static let itemFile = "item.json"
  private static let pageFile = "page.json"

  private func itemFolders() -> [URL] {
    guard let itemsFolder else { return [] }
    return (try? FileManager.default.contentsOfDirectory(at: itemsFolder, includingPropertiesForKeys: nil)) ?? []
  }

  private func read(_ folder: URL) throws -> SharedItem {
    try JSONDecoder().decode(SharedItem.self, from: Data(contentsOf: folder.appending(path: Self.itemFile)))
  }

  private func deleteItems(notOwnedBy id: String) {
    for folder in itemFolders() {
      do {
        if try read(folder).ownerId == id { continue }
      } catch is DecodingError {
        // Unreadable for good, and it may be someone else's.
      } catch {
        // Can't be read right now, for example before the first unlock. It stays hidden; a later sign-in retries.
        continue
      }
      do {
        try removeIfPresent(folder)
      } catch {
        logger.error("Couldn't delete another user's shared item: \(error.localizedDescription)")
      }
    }
  }

  private func removeIfPresent(_ url: URL) throws {
    do {
      try FileManager.default.removeItem(at: url)
    } catch CocoaError.fileNoSuchFile {
      return
    }
  }
}
