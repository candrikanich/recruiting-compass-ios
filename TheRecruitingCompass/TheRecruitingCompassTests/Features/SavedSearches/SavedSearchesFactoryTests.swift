import XCTest
@testable import TheRecruitingCompass

@MainActor
final class SavedSearchesFactoryTests: XCTestCase {
  nonisolated deinit {}

  private func makeFamilyManager() -> FamilyManager {
    FamilyManager(familyService: MockFamilyService(), authManager: MockAuthManager())
  }

  private func member(familyUnitId: String) -> FamilyMember {
    FamilyMember(
      id: "member-1", userId: "user-1", familyUnitId: familyUnitId, role: "parent",
      addedAt: "2026-01-01T00:00:00Z", user: nil
    )
  }

  func testScopeIsTheSelectedFamilyAndTheSignedInUser() {
    let familyManager = makeFamilyManager()
    familyManager.currentMember = member(familyUnitId: "family-A")

    XCTAssertEqual(
      SavedSearchesFactory.scope(for: familyManager),
      SavedSearchScope(userId: "user-1", familyUnitId: "family-A")
    )
  }

  func testScopeFollowsAFamilySwitch() {
    let familyManager = makeFamilyManager()
    familyManager.currentMember = member(familyUnitId: "family-A")
    familyManager.currentMember = member(familyUnitId: "family-B")

    XCTAssertEqual(SavedSearchesFactory.scope(for: familyManager)?.familyUnitId, "family-B")
  }

  func testNoScopeWithoutAFamilyOrABlankOne() {
    let familyManager = makeFamilyManager()
    XCTAssertNil(SavedSearchesFactory.scope(for: familyManager))

    familyManager.currentMember = member(familyUnitId: "  ")
    XCTAssertNil(SavedSearchesFactory.scope(for: familyManager))
  }
}

final class MockSavedSearchesRepositoryTests: XCTestCase {
  nonisolated deinit {}

  func testMockOnlyActsOnTheActiveFamily() async throws {
    let other = SavedSearch(id: "x", userId: "user-1", familyUnitId: "family-2", name: "Other")
    let mock = MockSavedSearchesRepository(rows: [other])

    let created = try await mock.create(SavedSearchDraft(name: "Mine"))
    let listed = try await mock.list()

    XCTAssertEqual(created.familyUnitId, "family-1")
    XCTAssertEqual(listed.map(\.id), [created.id])
    let error = await {
      do { _ = try await mock.setFavorite(id: "x", isFavorite: true); return nil as SavedSearchesError? } catch {
        return error as? SavedSearchesError
      }
    }()
    XCTAssertEqual(error, .readOnly)
  }
}
