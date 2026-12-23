import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "DashboardCache")

/// Who a cached dashboard belongs to. The data is about minors and the device may be shared, so an entry is only
/// ever returned to the exact account, family, athlete and role that wrote it.
struct DashboardCacheScope: Codable, Equatable, Sendable {
  let userId: String
  let familyUnitId: String
  let athleteId: String
  let role: String
}

enum DashboardCacheKind: String, Sendable {
  case summary, overview
}

struct DashboardCacheEntry<Value> {
  let value: Value
  let savedAt: Date
}

/// The last dashboard this device showed, kept in the app's own Application Support (never an App Group) so the
/// next launch paints it while the refresh runs. A storage or decode failure means "no cache", never an error.
/// Never holds guardian status or anything from `/api/guardian/*`.
struct DashboardCache: Sendable {
  /// Bump when the cached summary or overview shape changes: older entries are then discarded.
  static let currentVersion = 1

  static var live: DashboardCache {
    DashboardCache(directory: URL.applicationSupportDirectory.appending(path: "DashboardCache", directoryHint: .isDirectory))
  }

  let directory: URL
  var version = DashboardCache.currentVersion

  private struct Stamp: Codable {
    let version: Int
    let scope: DashboardCacheScope
    let savedAt: Date
  }

  private struct Envelope<Value: Codable>: Codable {
    let stamp: Stamp
    let value: Value
  }

  private struct Header: Decodable {
    let stamp: Stamp
  }

  func save<Value: Codable>(_ value: Value, _ kind: DashboardCacheKind, scope: DashboardCacheScope, savedAt: Date) {
    let url = file(kind, scope)
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      excludeFromBackup()
      let stamp = Stamp(version: version, scope: scope, savedAt: savedAt)
      try JSONEncoder().encode(Envelope(stamp: stamp, value: value))
        .write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    } catch {
      logger.debug("Could not save the dashboard cache: \(String(describing: type(of: error)))")
    }
  }

  /// nil when absent; an entry from another version or owner, or one that no longer decodes, is removed.
  func load<Value: Codable>(
    _ type: Value.Type, _ kind: DashboardCacheKind, scope: DashboardCacheScope
  ) -> DashboardCacheEntry<Value>? {
    let url = file(kind, scope)
    guard let data = try? Data(contentsOf: url) else { return nil }
    let decoder = JSONDecoder()
    guard let header = try? decoder.decode(Header.self, from: data),
          header.stamp.version == version, header.stamp.scope == scope,
          let envelope = try? decoder.decode(Envelope<Value>.self, from: data)
    else {
      discard(kind, scope: scope)
      return nil
    }
    return DashboardCacheEntry(value: envelope.value, savedAt: envelope.stamp.savedAt)
  }

  func discard(_ kind: DashboardCacheKind, scope: DashboardCacheScope) {
    remove(file(kind, scope))
  }

  /// Sign-out: everything, for every account.
  func purgeAll() {
    remove(directory)
  }

  /// Drops other accounts' entries, and those of families this account is no longer in.
  func retain(userId: String, familyUnitIds: Set<String>) {
    for user in children(of: directory) {
      guard user.lastPathComponent == userId else {
        remove(user)
        continue
      }
      for family in children(of: user) where !familyUnitIds.contains(family.lastPathComponent) {
        remove(family)
      }
    }
  }

  /// Drops the entries of athletes this family no longer has.
  func retain(athleteIds: Set<String>, userId: String, familyUnitId: String) {
    let family = directory
      .appending(path: userId, directoryHint: .isDirectory)
      .appending(path: familyUnitId, directoryHint: .isDirectory)
    for entry in children(of: family) {
      // "<athlete>.<kind>.json"
      let athleteId = entry.deletingPathExtension().deletingPathExtension().lastPathComponent
      if !athleteIds.contains(athleteId) { remove(entry) }
    }
  }

  private func file(_ kind: DashboardCacheKind, _ scope: DashboardCacheScope) -> URL {
    directory
      .appending(path: scope.userId, directoryHint: .isDirectory)
      .appending(path: scope.familyUnitId, directoryHint: .isDirectory)
      .appending(path: "\(scope.athleteId).\(kind.rawValue).json", directoryHint: .notDirectory)
  }

  private func children(of url: URL) -> [URL] {
    (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
  }

  private func remove(_ url: URL) {
    guard FileManager.default.fileExists(atPath: url.path) else { return }
    do {
      try FileManager.default.removeItem(at: url)
    } catch {
      logger.error("Could not remove the dashboard cache: \(String(describing: type(of: error)))")
    }
  }

  private func excludeFromBackup() {
    var url = directory
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? url.setResourceValues(values)
  }
}
