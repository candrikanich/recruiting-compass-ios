#if DEBUG
import SwiftUI

/// Debug-only launch target (`--profile-inbox-gallery`): the real Inbox over an in-memory service seeded with one lead
/// per state, so UI tests exercise filter, dismiss and assign without a backend or a sign-in. Optional
/// `--profile-inbox-load-fails-once`, `--profile-inbox-dismiss-fails`, `--profile-inbox-assign-fails`.
/// Compiled out of Release.
struct ProfileInboxGalleryApp: App {
  private let service = GalleryInboxService(arguments: ProcessInfo.processInfo.arguments)

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        ProfileInboxView(
          familyUnitId: "f1", userId: "u1", inboxService: service, interactionsService: GalleryInteractionsService())
          .navigationTitle("Inbox")
          .navigationBarTitleDisplayMode(.inline)
      }
    }
  }
}

private actor GalleryInboxService: ProfileInboxServicing {
  private struct StubError: Error {}

  private var leads: [ProfileLead]
  private var loadFailuresLeft: Int
  private let dismissFails: Bool
  private let assignFails: Bool

  init(arguments: [String]) {
    loadFailuresLeft = arguments.contains("--profile-inbox-load-fails-once") ? 1 : 0
    dismissFails = arguments.contains("--profile-inbox-dismiss-fails")
    assignFails = arguments.contains("--profile-inbox-assign-fails")
    leads = Self.seed()
  }

  func fetchInbox(familyUnitId: String) async throws -> ProfileInbox {
    if loadFailuresLeft > 0 {
      loadFailuresLeft -= 1
      throw StubError()
    }
    return ProfileInbox(
      leads: leads, counts: ProfileContactCounts(interestThisMonth: 2, contactThisMonth: 1, totalThisMonth: 3))
  }

  func dismiss(leadId: String, familyUnitId: String) async throws {
    if dismissFails { throw StubError() }
    leads = leads.map { $0.id == leadId ? $0.with(status: .dismissed, interactionId: nil) : $0 }
  }

  func resolve(leadId: String, interactionId: String, familyUnitId: String) async throws {
    if assignFails { throw StubError() }
    leads = leads.map { $0.id == leadId ? $0.with(status: .resolved, interactionId: interactionId) : $0 }
  }

  private static func seed() -> [ProfileLead] {
    func lead(
      _ id: String, _ type: ProfileLead.LeadType, _ name: String, _ status: ProfileLead.Status, hoursAgo: Double,
      program: String, school: String, interactionId: String? = nil, email: String? = nil, title: String? = nil,
      note: String = "Saw your film and would like to talk about a visit."
    ) -> ProfileLead {
      ProfileLead(
        id: id, type: type, coachName: name, coachEmail: email, coachTitle: title, schoolName: school, program: program,
        note: note, matchedCoachId: nil, status: status,
        interactionId: interactionId,
        createdAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-hoursAgo * 3600)))
    }
    return [
      lead(
        "l1", .interest, "Dana Reyes", .pending, hoursAgo: 2, program: "Women's soccer", school: "State University",
        email: "dana.reyes@example.edu", title: "Head coach",
        note: "Saw your film from the fall showcase and liked how you read the game. We have a camp in March and I'd "
          + "like to talk with you and your family about a visit. What does your spring schedule look like?"),
      lead("l2", .contact, "Lee Park", .pending, hoursAgo: 72, program: "Baseball", school: "Tech College"),
      lead("l3", .contact, "Sam Ortiz", .resolved, hoursAgo: 240, program: "Softball", school: "Valley State", interactionId: "i1"),
      lead("l4", .interest, "Pat Kim", .dismissed, hoursAgo: 48, program: "Volleyball", school: "Coastal University")
    ]
  }
}

private extension ProfileLead {
  func with(status: Status, interactionId: String?) -> ProfileLead {
    ProfileLead(
      id: id, type: type, coachName: coachName, coachEmail: coachEmail, coachTitle: coachTitle, schoolName: schoolName,
      program: program, note: note, matchedCoachId: matchedCoachId, status: status, interactionId: interactionId,
      createdAt: createdAt)
  }
}

private struct GalleryInteractionsService: InteractionsManaging {
  private struct StubError: Error {}

  private let school = School(
    id: "s1", userId: "u1", name: "State University", location: nil, city: nil, state: nil, division: nil,
    conference: nil, ranking: nil, isFavorite: false, website: nil, faviconUrl: nil, twitterHandle: nil,
    instagramHandle: nil, ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil, pros: [], cons: [],
    offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil, coachingStyle: nil,
    recruitingApproach: nil, communicationStyle: nil, successMetrics: nil, familyUnitId: "f1", createdBy: nil,
    updatedBy: nil, createdAt: "2026-12-01T10:00:00Z", updatedAt: "2026-12-01T10:00:00Z")
  private let coach = Coach(
    id: "c1", firstName: "Jordan", lastName: "Hale", position: "head", schoolId: "s1",
    createdAt: "2026-12-01T10:00:00Z", updatedAt: "2026-12-01T10:00:00Z")

  func fetchSchools(familyUnitId: String) async throws -> [School] { [school] }
  func fetchCoaches(familyUnitId: String) async throws -> [Coach] { [coach] }
  func createInteraction(_ interaction: InteractionCreateRequest) async throws -> Interaction {
    Interaction(
      id: "i-new", type: .email, direction: .inbound, schoolId: interaction.schoolId, coachId: interaction.coachId,
      subject: interaction.subject, content: interaction.content, sentiment: nil, occurredAt: interaction.occurredAt,
      loggedBy: interaction.loggedBy, attachments: nil, familyUnitId: interaction.familyUnitId,
      createdAt: interaction.occurredAt, updatedAt: nil)
  }
  func createCoach(_ coach: CoachCreateRequest) async throws -> Coach { throw StubError() }

  func fetchInteractions(familyUnitId: String) async throws -> [Interaction] { [] }
  func fetchSchoolContactSignals(familyUnitId: String) async throws -> [SchoolContactSignal] { [] }
  func fetchInteractionsForUser(userId: String) async throws -> [Interaction] { [] }
  func fetchInteraction(id: String) async throws -> Interaction { throw StubError() }
  func fetchLoggedByUserName(userId: String) async throws -> String { "Alex" }
  func uploadAttachment(interactionId: String, fileName: String, fileData: Data) async throws -> String { throw StubError() }
  func deleteInteraction(id: String) async throws {}
  func cascadeDeleteInteraction(id: String) async throws -> CascadeDeleteResult { throw StubError() }
}
#endif
