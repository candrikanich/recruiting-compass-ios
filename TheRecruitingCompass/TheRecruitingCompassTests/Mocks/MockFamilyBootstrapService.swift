import Foundation
import os
@testable import TheRecruitingCompass

final class MockFamilyBootstrapService: FamilyBootstrapFetching, @unchecked Sendable {
  var stubbed = FamilyBootstrap(memberships: [], players: [], families: [:])
  var error: Error?
  private let calls = OSAllocatedUnfairLock(initialState: 0)

  var callCount: Int { calls.withLock { $0 } }

  func fetchBootstrap(userId: String) async throws -> FamilyBootstrap {
    calls.withLock { $0 += 1 }
    if let error { throw error }
    return stubbed
  }
}
