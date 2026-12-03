import Foundation
@testable import TheRecruitingCompass

final class MockNuxProgressService: NuxProgressManaging, @unchecked Sendable {
  var stubbedProgress: NuxProgress = .empty
  var shouldThrowOnFetch = false
  var shouldThrowOnSave = false
  var mockError: Error = NSError(domain: "MockNuxProgress", code: 0)

  private(set) var fetchCallCount = 0
  private(set) var saveCallCount = 0
  private(set) var lastSavedProgress: NuxProgress?
  private(set) var lastSavedUserId: String?
  private(set) var savedUserIds: [String] = []
  private(set) var savedProgresses: [NuxProgress] = []

  /// Awaited inside `fetchNuxProgress` so tests can hold a fetch in flight.
  var fetchGate: (@Sendable () async -> Void)?

  /// Awaited inside `saveNuxProgress` after the call is recorded, so tests can hold a save in flight.
  var saveGate: (@Sendable () async -> Void)?
  /// 1-based save calls that throw, so a test can fail one save while a later one succeeds.
  var failingSaveCalls: Set<Int> = []

  func fetchNuxProgress(userId: String) async throws -> NuxProgress {
    fetchCallCount += 1
    await fetchGate?()
    if shouldThrowOnFetch { throw mockError }
    return stubbedProgress
  }

  func saveNuxProgress(userId: String, progress: NuxProgress) async throws {
    saveCallCount += 1
    let callNumber = saveCallCount
    lastSavedUserId = userId
    lastSavedProgress = progress
    savedUserIds.append(userId)
    savedProgresses.append(progress)
    await saveGate?()
    if shouldThrowOnSave || failingSaveCalls.contains(callNumber) { throw mockError }
  }
}
