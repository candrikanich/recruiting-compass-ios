import Foundation

/// Feature-local composition root for saved searches.
enum SavedSearchesFactory {
  /// The scope of the family the user has selected right now, read on each call so a family switch applies
  /// to the very next request.
  @MainActor
  static func scope(for familyManager: FamilyManager) -> SavedSearchScope? {
    guard let userId = familyManager.currentMember?.userId, let familyUnitId = familyManager.resolvedFamilyUnitId
    else { return nil }
    return SavedSearchScope(userId: userId, familyUnitId: familyUnitId)
  }

  @MainActor
  static func makeRepository(
    supabaseManager: SupabaseManager = .shared,
    familyManager: FamilyManager? = nil
  ) -> any SavedSearchesRepository {
    let familyManager = familyManager ?? .shared
    return SavedSearchesRepositoryImpl(
      client: supabaseManager.client,
      scope: { await MainActor.run { scope(for: familyManager) } }
    )
  }

  @MainActor
  static func makeViewModel(for list: RecentSearchList) -> SavedSearchesViewModel {
    SavedSearchesViewModel(list: list, repository: makeRepository())
  }
}
