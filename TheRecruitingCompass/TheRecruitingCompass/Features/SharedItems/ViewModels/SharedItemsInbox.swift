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

  /// The extension writes while the app is in the background, so the app rereads when it comes forward.
  func reload() {
    items = store.items()
  }

  /// False when the item couldn't be deleted; it stays in the list.
  func discard(_ item: SharedItem) -> Bool {
    defer { reload() }
    do {
      try store.remove(item)
      return true
    } catch {
      logger.error("Couldn't discard a shared item: \(error.localizedDescription)")
      return false
    }
  }

  func deleteAll() {
    do {
      try store.removeAll()
    } catch {
      logger.error("Couldn't delete shared items at sign-out: \(error.localizedDescription)")
    }
    reload()
  }
}
