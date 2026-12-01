import Foundation
@testable import TheRecruitingCompass

final class MockFeatureFlagService: FeatureFlagFetching, @unchecked Sendable {
  var disabledKeys: [String] = []
  var error: Error?
  /// How long a fetch takes to answer, so a test can ask a question while the refresh is still in flight.
  var delay: Duration = .zero
  private(set) var fetchCount = 0

  func fetchDisabledFeatureKeys() async throws -> [String] {
    fetchCount += 1
    if delay > .zero { try await Task.sleep(for: delay) }
    if let error { throw error }
    return disabledKeys
  }
}
