import Foundation
import Observation
import OSLog

private let assignLogger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ProfileInbox")

/// The Assign coach flow (web `AssignCoachModal.vue`): pick a school and a coach (or add one), log the lead as an
/// inbound interaction, then mark the lead resolved with it.
@Observable
@MainActor
final class AssignCoachViewModel {
  static let failureMessage = String(localized: "Check your connection and try again.")

  let lead: ProfileLead
  private(set) var schools: [School] = []
  private var allCoaches: [Coach] = []
  var schoolId = "" {
    didSet {
      guard schoolId != oldValue else { return }
      selectedCoachId = ""
    }
  }
  var selectedCoachId = ""
  var isCreatingCoach = false
  var firstName: String
  var lastName: String
  var email: String
  var role: CoachRole = .head
  private(set) var isLoading = true
  private(set) var isSubmitting = false
  private(set) var submitError: String?
  private(set) var didResolve = false

  let writeGate = WriteGate()
  private let inboxService: any ProfileInboxServicing
  private let interactionsService: any InteractionsManaging
  private let familyUnitId: String?
  private let userId: String?
  /// What an earlier attempt already wrote, with the choices it was written for. A retry reuses it only while those
  /// choices are unchanged; otherwise the parent changed their mind and the old coach or interaction would be the wrong one.
  private var createdCoach: (id: String, key: String)?
  private var createdInteraction: (id: String, key: String)?

  init(
    lead: ProfileLead, familyUnitId: String?, userId: String?, inboxService: any ProfileInboxServicing,
    interactionsService: any InteractionsManaging
  ) {
    self.lead = lead
    self.familyUnitId = familyUnitId
    self.userId = userId
    self.inboxService = inboxService
    self.interactionsService = interactionsService
    let name = Self.splitName(lead.coachName)
    firstName = name.first
    lastName = name.last
    email = lead.coachEmail ?? ""
  }

  nonisolated deinit {}

  var coachesAtSchool: [Coach] { allCoaches.filter { $0.schoolId == schoolId } }

  var canConfirm: Bool {
    guard !schoolId.isEmpty, !isSubmitting else { return false }
    if isCreatingCoach {
      return !firstName.trimmingCharacters(in: .whitespaces).isEmpty
        && !lastName.trimmingCharacters(in: .whitespaces).isEmpty
    }
    return !selectedCoachId.isEmpty
  }

  func load() async {
    guard let familyUnitId = FamilyUnitID.normalized(familyUnitId) else {
      isLoading = false
      submitError = FamilyUnitID.MissingError.missing.errorDescription
      return
    }
    async let fetchedSchools = interactionsService.fetchSchools(familyUnitId: familyUnitId)
    async let fetchedCoaches = interactionsService.fetchCoaches(familyUnitId: familyUnitId)
    do {
      schools = try await fetchedSchools
      allCoaches = try await fetchedCoaches
      if let match = schools.first(where: { Self.sameName($0.name, lead.schoolName) }) { schoolId = match.id }
    } catch {
      assignLogger.error("Assign sheet load failed: \(String(describing: error), privacy: .public)")
      submitError = Self.failureMessage
    }
    isLoading = false
  }

  func startCreatingCoach() {
    isCreatingCoach = true
    selectedCoachId = ""
  }

  func selectExistingCoach(_ id: String) {
    isCreatingCoach = false
    selectedCoachId = id
  }

  /// Runs the three writes in order. Each one that lands is remembered, so a failure part-way and a retry never
  /// leaves two coaches or two interactions behind.
  func confirm() async {
    guard await !writeGate.blocksWrite() else { return }
    guard canConfirm, let familyUnitId = FamilyUnitID.normalized(familyUnitId), let userId else { return }
    isSubmitting = true
    submitError = nil
    defer { isSubmitting = false }
    do {
      let interactionId = try await interactionId(familyUnitId: familyUnitId, userId: userId)
      try await inboxService.resolve(leadId: lead.id, interactionId: interactionId, familyUnitId: familyUnitId)
      didResolve = true
    } catch let error as ProfileInboxError {
      submitError = error.message ?? Self.failureMessage
    } catch {
      assignLogger.error("Assign failed: \(String(describing: error), privacy: .public)")
      submitError = await writeGate.explanation(for: error) ?? Self.failureMessage
    }
  }

  private func interactionId(familyUnitId: String, userId: String) async throws -> String {
    let coachId = try await coachId(familyUnitId: familyUnitId, userId: userId)
    let key = "\(schoolId)|\(coachId)"
    if let createdInteraction, createdInteraction.key == key { return createdInteraction.id }
    let isInterest = lead.type == .interest
    let request = try InteractionCreateRequest(
      schoolId: schoolId, coachId: coachId,
      type: isInterest ? .interest : .email, direction: .inbound, occurredAt: Date(),
      subject: isInterest ? String(localized: "Interest via public profile") : String(localized: "Contact via public profile"),
      content: lead.note ?? "", sentiment: nil, loggedBy: userId, familyUnitId: familyUnitId)
    let created = try await interactionsService.createInteraction(request)
    createdInteraction = (created.id, key)
    return created.id
  }

  private func coachId(familyUnitId: String, userId: String) async throws -> String {
    guard isCreatingCoach else { return selectedCoachId }
    let key = [schoolId, firstName, lastName, email, role.rawValue].map { $0.trimmingCharacters(in: .whitespaces) }
      .joined(separator: "|")
    if let createdCoach, createdCoach.key == key { return createdCoach.id }
    let trimmedEmail = email.trimmingCharacters(in: .whitespaces)
    let request = try CoachCreateRequest(
      schoolId: schoolId, userId: userId, familyUnitId: familyUnitId, role: role.rawValue,
      firstName: firstName.trimmingCharacters(in: .whitespaces),
      lastName: lastName.trimmingCharacters(in: .whitespaces),
      email: trimmedEmail.isEmpty ? nil : trimmedEmail, source: "Public profile lead")
    let created = try await interactionsService.createCoach(request)
    createdCoach = (created.id, key)
    return created.id
  }

  /// Everything before the last space is the first name, as on web.
  static func splitName(_ full: String) -> (first: String, last: String) {
    let trimmed = full.trimmingCharacters(in: .whitespaces)
    guard let space = trimmed.lastIndex(of: " ") else { return (trimmed, "") }
    return (
      String(trimmed[..<space]).trimmingCharacters(in: .whitespaces),
      String(trimmed[trimmed.index(after: space)...]).trimmingCharacters(in: .whitespaces)
    )
  }

  private static func sameName(_ school: String, _ leadSchool: String?) -> Bool {
    guard let leadSchool else { return false }
    return school.caseInsensitiveCompare(leadSchool) == .orderedSame
  }
}
