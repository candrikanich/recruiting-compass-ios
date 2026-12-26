import Foundation
@testable import TheRecruitingCompass

final class MockRecommendationLettersService: RecommendationLettersManaging, @unchecked Sendable {
  var lettersByFamily: [String: [RecommendationLetter]] = [:]
  var error: Error?
  /// When set, a fetch waits here until opened.
  var fetchGate: AsyncGate?
  private(set) var created: [RecommendationLetterPayload] = []
  private(set) var updated: [(id: String, payload: RecommendationLetterPayload)] = []
  private(set) var deleted: [String] = []

  func fetchLetters(familyUnitId: String) async throws -> [RecommendationLetter] {
    let result = lettersByFamily[familyUnitId] ?? []
    await fetchGate?.wait()
    if let error { throw error }
    return result
  }

  func createLetter(_ payload: RecommendationLetterPayload) async throws -> RecommendationLetter {
    if let error { throw error }
    created.append(payload)
    return .mock(id: "new", name: payload.draft.writerName, familyUnitId: payload.owner?.familyUnitId)
  }

  func updateLetter(id: String, _ payload: RecommendationLetterPayload) async throws -> RecommendationLetter {
    if let error { throw error }
    updated.append((id, payload))
    return .mock(id: id, name: payload.draft.writerName, status: payload.draft.status)
  }

  func deleteLetter(id: String) async throws {
    if let error { throw error }
    deleted.append(id)
  }
}

extension RecommendationLetter {
  static func mock(
    id: String = "l1", name: String = "Ms. Rivera", status: LetterStatus = .requested, requested: String? = nil,
    due: String? = nil, familyUnitId: String? = "fam-1"
  ) -> RecommendationLetter {
    RecommendationLetter(
      id: id, familyUnitId: familyUnitId, writerName: name, writerTitle: "Teacher", writerEmail: "writer@example.com",
      relationship: "Teacher", status: status, requestedDate: requested, dueDate: due, receivedDate: nil, notes: "Note")
  }
}
