import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "SharedItems")

/// The signed-in user's shared items, as the menu row, the Home card, the list and the sign-out warning see them.
@Observable
@MainActor
final class SharedItemsInbox {
  static let shared = SharedItemsInbox(store: .shared, isShipped: isExtensionInstalled(in: .main))

  private(set) var items: [SharedItem] = []
  /// Shown on the list when an item couldn't be deleted.
  var errorText: String?
  /// Every entry point stays hidden in a build without the share extension, where nothing could ever arrive.
  let isShipped: Bool
  private let store: SharedItemStore

  init(store: SharedItemStore, isShipped: Bool) {
    self.store = store
    self.isShipped = isShipped
  }

  nonisolated deinit {}

  nonisolated static func isExtensionInstalled(in bundle: Bundle) -> Bool {
    guard let plugIns = bundle.builtInPlugInsURL else { return false }
    return FileManager.default.fileExists(atPath: plugIns.appending(path: "TheRecruitingCompassShare.appex").path)
  }

  func userChanged(to userId: String?) {
    store.setOwner(userId)
    reload()
  }

  /// Once the account is gone its shared items go too. Nil when no deletion is scheduled.
  func accountDeletionChanged(to date: Date?) {
    store.setAccountDeletionDate(date)
  }

  /// The extension writes while the app is in the background, so the app rereads when it comes forward.
  func reload() {
    items = store.items()
  }

  func discard(_ item: SharedItem) {
    remove(item, onFailure: String(localized: "Couldn't discard that. Please try again."))
  }

  /// The item is a real record now. If its copy here can't be deleted, saying so stops it being saved twice.
  func removeSaved(_ item: SharedItem) {
    remove(item, onFailure: String(localized: "It was saved, but it's still in this list. Discard it here."))
  }

  /// Nil when the item has no file, or the file is gone.
  func fileURL(for item: SharedItem) -> URL? {
    guard let url = store.fileURL(for: item), FileManager.default.fileExists(atPath: url.path) else { return nil }
    return url
  }

  /// An unreadable page is treated as a bare link: the user can still fill in the form.
  func page(for item: SharedItem) -> SharedPage? {
    do {
      return try store.page(for: item)
    } catch {
      logger.error("Couldn't read a shared page: \(error.localizedDescription)")
      return nil
    }
  }

  private func remove(_ item: SharedItem, onFailure message: String) {
    do {
      try store.remove(item)
      reload()
    } catch {
      logger.error("Couldn't delete a shared item: \(error.localizedDescription)")
      reload()
      // A delete that failed partway can still have taken the item off the list.
      if items.contains(item) { errorText = message }
    }
  }

  /// Only a sign-out the user chose deletes items. When the app signs someone out itself, there is no chance to warn,
  /// so their items stay on disk, hidden, until they sign back in or someone else does.
  func signOut(_ action: () async -> Void) async {
    await action()
    deleteAll()
  }

  private func deleteAll() {
    do {
      try store.removeAll()
    } catch {
      logger.error("Couldn't delete shared items at sign-out: \(error.localizedDescription)")
    }
    reload()
  }
}
