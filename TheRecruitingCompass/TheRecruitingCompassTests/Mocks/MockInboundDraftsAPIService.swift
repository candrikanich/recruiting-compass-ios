import Foundation
@testable import TheRecruitingCompass

final class MockInboundDraftsAPIService: InboundDraftsAPIManaging, @unchecked Sendable {
  var draftsToReturn: [InboundEmailDraft] = []
  var addressesToReturn: [InboundFamilyAddress] = [
    InboundFamilyAddress(familyUnitId: "family-1", familyName: "Smith Family", address: "family-a1b2c3d4@inbound.therecruitingcompass.com")
  ]
  var confirmResponse = InboundDraftConfirmResponse(ok: true, interactionId: "interaction-1")
  var discardResponse = InboundDraftDiscardResponse(ok: true)

  var errorToThrow: Error?

  var lastConfirmedDraftId: String?
  var lastConfirmedSchoolId: String?
  var lastConfirmedCoachId: String?
  var lastConfirmedType: InteractionType?
  var lastConfirmedDirection: Direction?
  var lastConfirmedOccurredAt: Date?
  var lastConfirmedSubject: String?
  var lastConfirmedContent: String?
  var lastDiscardedDraftId: String?
  var confirmCallCount = 0
  var discardCallCount = 0
  var forwardingAddressCallCount = 0

  /// When set, the list fetch waits here until opened (holds a screen in its loading state).
  var fetchGate: AsyncGate?

  func fetchPendingDrafts(accessToken: String?) async throws -> [InboundEmailDraft] {
    await fetchGate?.wait()
    if let errorToThrow { throw errorToThrow }
    return draftsToReturn
  }

  func confirmDraft(
    id: String,
    schoolId: String?,
    coachId: String?,
    type: InteractionType,
    direction: Direction,
    occurredAt: Date,
    subject: String?,
    content: String?,
    accessToken: String?
  ) async throws -> InboundDraftConfirmResponse {
    confirmCallCount += 1
    lastConfirmedDraftId = id
    lastConfirmedSchoolId = schoolId
    lastConfirmedCoachId = coachId
    lastConfirmedType = type
    lastConfirmedDirection = direction
    lastConfirmedOccurredAt = occurredAt
    lastConfirmedSubject = subject
    lastConfirmedContent = content
    if let errorToThrow { throw errorToThrow }
    return confirmResponse
  }

  func discardDraft(id: String, accessToken: String?) async throws -> InboundDraftDiscardResponse {
    discardCallCount += 1
    lastDiscardedDraftId = id
    if let errorToThrow { throw errorToThrow }
    return discardResponse
  }

  /// Holds the family-label request in flight until opened.
  var forwardingAddressGate: AsyncGate?

  func fetchForwardingAddress(accessToken: String?) async throws -> [InboundFamilyAddress] {
    forwardingAddressCallCount += 1
    await forwardingAddressGate?.wait()
    if let errorToThrow { throw errorToThrow }
    return addressesToReturn
  }
}
