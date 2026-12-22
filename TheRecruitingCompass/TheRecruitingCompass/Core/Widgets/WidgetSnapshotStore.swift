import Foundation
import OSLog
import WidgetKit

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "WidgetSnapshot")

/// The one file the app and its widgets share. Without the App Group entitlement there is no shared folder, and
/// every call does nothing.
struct WidgetSnapshotStore {
  static let appGroup = "group.com.chrisandrikanich.TheRecruitingCompass"
  static let shared = WidgetSnapshotStore(
    directory: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup),
    reloadWidgets: { WidgetCenter.shared.reloadAllTimelines() })

  private let file: URL?
  private let reloadWidgets: () -> Void

  init(directory: URL?, reloadWidgets: @escaping () -> Void) {
    file = directory?.appending(path: "widget-snapshot.json")
    self.reloadWidgets = reloadWidgets
  }

  /// nil when nothing was saved or it can't be read: the widget asks the person to open the app.
  func load() -> WidgetSnapshot? {
    guard let file, let data = try? Data(contentsOf: file) else { return nil }
    return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
  }

  func save(_ snapshot: WidgetSnapshot) {
    guard let file else { return }
    do {
      let data = try JSONEncoder().encode(snapshot)
      try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      reloadWidgets()
    } catch {
      logger.error("Couldn't save the widget snapshot: \(error.localizedDescription)")
      // What is there now may belong to someone who just signed out.
      clear()
    }
  }

  /// What is saved belongs to the athlete being left. Not on the first selection after launch, which would throw
  /// away a good snapshot, and not on sign-out, which saves its own.
  func viewedAthleteChanged(from previousId: String?, isSignedIn: Bool) {
    if previousId != nil, isSignedIn { clear() }
  }

  func clear() {
    guard let file else { return }
    do {
      try FileManager.default.removeItem(at: file)
    } catch CocoaError.fileNoSuchFile {
      return
    } catch {
      logger.error("Couldn't clear the widget snapshot: \(error.localizedDescription)")
    }
    reloadWidgets()
  }
}
