import Foundation
@testable import TheRecruitingCompass

enum InboxFixtures {
  static func lead(
    id: String = "l1", type: ProfileLead.LeadType = .contact, name: String = "Dana Reyes",
    status: ProfileLead.Status = .pending, school: String? = "State University", program: String? = "Soccer",
    note: String? = "Saw your film", interactionId: String? = nil, createdAt: String = "2026-12-18T12:00:00.123456+00:00",
    email: String? = "dana@state.edu", title: String? = nil
  ) -> ProfileLead {
    ProfileLead(
      id: id, type: type, coachName: name, coachEmail: email, coachTitle: title, schoolName: school,
      program: program, note: note, matchedCoachId: nil, status: status, interactionId: interactionId,
      createdAt: createdAt)
  }

  static func inbox(_ leads: [ProfileLead], interest: Int = 0, contact: Int = 0) -> ProfileInbox {
    ProfileInbox(
      leads: leads,
      counts: ProfileContactCounts(interestThisMonth: interest, contactThisMonth: contact, totalThisMonth: interest + contact))
  }

  static func school(id: String = "s1", name: String = "State University") -> School {
    School(
      id: id, userId: "u1", name: name, location: nil, city: nil, state: nil, division: nil, conference: nil,
      ranking: nil, isFavorite: false, website: nil, faviconUrl: nil, twitterHandle: nil, instagramHandle: nil,
      ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil, pros: [], cons: [], offerDetails: nil,
      academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil, recruitingApproach: nil,
      communicationStyle: nil, successMetrics: nil, familyUnitId: "f1", createdBy: nil, updatedBy: nil,
      createdAt: "2026-12-01T10:00:00Z", updatedAt: "2026-12-01T10:00:00Z")
  }

  static func coach(id: String = "c1", first: String = "Jordan", last: String = "Hale", schoolId: String = "s1") -> Coach {
    Coach(
      id: id, firstName: first, lastName: last, position: "head", schoolId: schoolId,
      createdAt: "2026-12-01T10:00:00Z", updatedAt: "2026-12-01T10:00:00Z")
  }
}

struct InboxTestError: Error {}

/// Scripted `ProfileInboxServicing`: records every call and answers from closures a test can swap.
final class StubInboxService: ProfileInboxServicing, @unchecked Sendable {
  var onFetch: (String) async throws -> ProfileInbox = { _ in InboxFixtures.inbox([]) }
  var dismissError: Error?
  /// Holds `dismiss` / `resolve` until opened so a test can tap again mid-request.
  var dismissGate: AsyncGate?
  var resolveGate: AsyncGate?
  var resolveError: Error?
  private(set) var fetchedFamilies: [String] = []
  private(set) var dismissed: [String] = []
  struct Resolution { let leadId: String; let interactionId: String; let familyUnitId: String }
  private(set) var resolved: [Resolution] = []

  func fetchInbox(familyUnitId: String) async throws -> ProfileInbox {
    fetchedFamilies.append(familyUnitId)
    return try await onFetch(familyUnitId)
  }

  func dismiss(leadId: String, familyUnitId: String) async throws {
    dismissed.append(leadId)
    await dismissGate?.wait()
    if let dismissError { throw dismissError }
  }

  func resolve(leadId: String, interactionId: String, familyUnitId: String) async throws {
    await resolveGate?.wait()
    resolved.append(Resolution(leadId: leadId, interactionId: interactionId, familyUnitId: familyUnitId))
    if let resolveError { throw resolveError }
  }
}

/// `InteractionsManaging` where each write can be failed on its own, which `MockInteractionsService` cannot do.
final class ScriptedInteractionsService: InteractionsManaging, @unchecked Sendable {
  var schools: [School] = []
  var coaches: [Coach] = []
  var createCoachError: Error?
  var createInteractionError: Error?
  private(set) var coachRequests: [CoachCreateRequest] = []
  private(set) var interactionRequests: [InteractionCreateRequest] = []

  func fetchSchools(familyUnitId: String) async throws -> [School] { schools }
  func fetchCoaches(familyUnitId: String) async throws -> [Coach] { coaches }

  func createCoach(_ coach: CoachCreateRequest) async throws -> Coach {
    coachRequests.append(coach)
    if let createCoachError { throw createCoachError }
    return Coach(
      id: "new-coach-\(coachRequests.count)", firstName: coach.firstName, lastName: coach.lastName,
      schoolId: coach.schoolId, createdAt: "", updatedAt: "")
  }

  func createInteraction(_ interaction: InteractionCreateRequest) async throws -> Interaction {
    interactionRequests.append(interaction)
    if let createInteractionError { throw createInteractionError }
    return Interaction(
      id: "new-interaction-\(interactionRequests.count)", type: .email, direction: .inbound,
      schoolId: interaction.schoolId, coachId: interaction.coachId, subject: interaction.subject,
      content: interaction.content, sentiment: nil, occurredAt: interaction.occurredAt, loggedBy: interaction.loggedBy,
      attachments: nil, familyUnitId: interaction.familyUnitId, createdAt: interaction.occurredAt, updatedAt: nil)
  }

  func fetchInteractions(familyUnitId: String) async throws -> [Interaction] { [] }
  func fetchSchoolContactSignals(familyUnitId: String) async throws -> [SchoolContactSignal] { [] }
  func fetchInteractionsForUser(userId: String) async throws -> [Interaction] { [] }
  func fetchInteraction(id: String) async throws -> Interaction { throw InboxTestError() }
  func fetchLoggedByUserName(userId: String) async throws -> String { "" }
  func uploadAttachment(interactionId: String, fileName: String, fileData: Data) async throws -> String { "" }
  func deleteInteraction(id: String) async throws {}
  func cascadeDeleteInteraction(id: String) async throws -> CascadeDeleteResult { throw InboxTestError() }
}
