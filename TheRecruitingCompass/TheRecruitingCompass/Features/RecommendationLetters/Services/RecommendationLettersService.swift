import Foundation
import Supabase

protocol RecommendationLettersManaging: Sendable {
  func fetchLetters(familyUnitId: String) async throws -> [RecommendationLetter]
  func createLetter(_ payload: RecommendationLetterPayload) async throws -> RecommendationLetter
  func updateLetter(id: String, _ payload: RecommendationLetterPayload) async throws -> RecommendationLetter
  func deleteLetter(id: String) async throws
}

final class RecommendationLettersServiceImpl: RecommendationLettersManaging, Sendable {
  private static let table = "recommendation_letters"
  private let supabaseManager: SupabaseManager

  init(supabaseManager: SupabaseManager = .shared) {
    self.supabaseManager = supabaseManager
  }

  func fetchLetters(familyUnitId: String) async throws -> [RecommendationLetter] {
    try await supabaseManager.client.from(Self.table)
      .select()
      .eq("family_unit_id", value: familyUnitId)
      .execute()
      .value
  }

  func createLetter(_ payload: RecommendationLetterPayload) async throws -> RecommendationLetter {
    try await supabaseManager.client.from(Self.table)
      .insert(payload)
      .select()
      .single()
      .execute()
      .value
  }

  func updateLetter(id: String, _ payload: RecommendationLetterPayload) async throws -> RecommendationLetter {
    try await supabaseManager.client.from(Self.table)
      .update(payload)
      .eq("id", value: id)
      .select()
      .single()
      .execute()
      .value
  }

  func deleteLetter(id: String) async throws {
    try await supabaseManager.client.from(Self.table)
      .delete()
      .eq("id", value: id)
      .executeChangingRows()
  }
}
