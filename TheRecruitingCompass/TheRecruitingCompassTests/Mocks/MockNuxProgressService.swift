import Foundation
@testable import TheRecruitingCompass

/// Saves run off the main actor, so the recorded state sits behind a lock the test thread can read safely.
final class MockNuxProgressService: NuxProgressManaging, @unchecked Sendable {
  var stubbedProgress: NuxProgress = .empty
  var shouldThrowOnFetch = false
  var shouldThrowOnSave = false
  var mockError: Error = NSError(domain: "MockNuxProgress", code: 0)

  /// Awaited inside `fetchNuxProgress` so tests can hold a fetch in flight.
  var fetchGate: (@Sendable () async -> Void)?
  /// Awaited inside `saveNuxProgress` after the call is recorded, so tests can hold a save in flight.
  var saveGate: (@Sendable () async -> Void)?
  /// 1-based save calls that throw, so a test can fail one save while a later one succeeds.
  var failingSaveCalls: Set<Int> = []

  private let lock = NSLock()
  private var fetchCalls = 0
  private var saves: [(userId: String, progress: NuxProgress)] = []

  var fetchCallCount: Int { lock.withLock { fetchCalls } }
  var saveCallCount: Int { lock.withLock { saves.count } }
  var lastSavedProgress: NuxProgress? { lock.withLock { saves.last?.progress } }
  var lastSavedUserId: String? { lock.withLock { saves.last?.userId } }
  var savedUserIds: [String] { lock.withLock { saves.map(\.userId) } }
  var savedProgresses: [NuxProgress] { lock.withLock { saves.map(\.progress) } }

  func fetchNuxProgress(userId: String) async throws -> NuxProgress {
    lock.withLock { fetchCalls += 1 }
    await fetchGate?()
    if shouldThrowOnFetch { throw mockError }
    return stubbedProgress
  }

  func saveNuxProgress(userId: String, progress: NuxProgress) async throws {
    let callNumber = lock.withLock {
      saves.append((userId, progress))
      return saves.count
    }
    await saveGate?()
    if shouldThrowOnSave || failingSaveCalls.contains(callNumber) { throw mockError }
  }
}
