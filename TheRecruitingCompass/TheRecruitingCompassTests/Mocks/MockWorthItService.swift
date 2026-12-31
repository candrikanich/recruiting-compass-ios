import Foundation
import Supabase
@testable import TheRecruitingCompass

/// One event's answers column, which only takes a save made over the version it's at.
final class MockWorthItService: WorthItManaging, @unchecked Sendable {
  var column: AnyJSON?
  var version = 1
  var fetchError: Error?
  var saveError: Error?
  /// The server matches no row, as when an access rule refuses the save.
  var refusesQuietly = false
  /// Runs between a save's own read and its write, as a relative's save would.
  var beforeSave: ((MockWorthItService) -> Void)?
  private(set) var saveCount = 0
  private(set) var familyIds: Set<String> = []

  func fetch(eventId: String, familyUnitId: String) async throws -> WorthItColumn {
    familyIds.insert(familyUnitId)
    if let fetchError { throw fetchError }
    return WorthItColumn(answers: column, updatedAt: "v\(version)")
  }

  func save(_ answers: AnyJSON, over version: String?, eventId: String, familyUnitId: String) async throws -> WorthItColumn? {
    saveCount += 1
    familyIds.insert(familyUnitId)
    beforeSave?(self)
    if let saveError { throw saveError }
    guard !refusesQuietly, version == "v\(self.version)" else { return nil }
    relativeSaves(answers)
    return WorthItColumn(answers: column, updatedAt: "v\(self.version)")
  }

  func relativeSaves(_ answers: AnyJSON) {
    column = answers == .null ? Optional<AnyJSON>.none : .some(answers)
    version += 1
  }
}
