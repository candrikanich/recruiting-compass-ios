import XCTest
@testable import TheRecruitingCompass

@MainActor
final class UserScopedStateResetTests: XCTestCase {
  nonisolated deinit {}

  func testSignOutResetClearsRecentSearchesForEveryList() {
    let suiteName = "UserScopedStateResetTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }
    let recents = RecentSearchesStore(defaults: defaults)
    for list in RecentSearchList.allCases { recents.record("ohio", for: list) }
    XCTAssertEqual(RecentSearchList.allCases.map { recents.recents(for: $0) }.filter { !$0.isEmpty }.count, RecentSearchList.allCases.count)

    UserScopedStateReset.run(
      familyManager: FamilyManager(familyService: MockFamilyService(), authManager: MockAuthManager()),
      nuxProgressManager: NuxProgressManager(service: MockNuxProgressService()),
      onboardingManager: OnboardingManager(),
      entitlementStore: EntitlementStore(service: MockEntitlementService()),
      recentSearches: recents
    )

    for list in RecentSearchList.allCases {
      XCTAssertEqual(recents.recents(for: list), [], "\(list) recents survived sign-out")
    }
  }
}
