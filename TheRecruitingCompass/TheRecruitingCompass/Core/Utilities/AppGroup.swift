import Foundation

/// The folder the app shares with its extensions. The name must match the App Groups entitlement of every target.
nonisolated enum AppGroup {
  static let identifier = "group.com.chrisandrikanich.TheRecruitingCompass"

  /// nil when the entitlement is missing.
  static var directory: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
  }
}
