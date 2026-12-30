import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "PendingAthlete")

/// What the parent's day-one card knows about an athlete who has not joined: their name, the invite, the top school
/// and read-only steps for the grade the parent staged. Everything is the family's (never the signed-in parent's own
/// profile). A failed read keeps what was already shown for this family: blanking it would ask for an invite that
/// was already sent.
@Observable
@MainActor
final class PendingAthleteViewModel {

  nonisolated deinit {}

  private(set) var athleteFirstName: String?
  private(set) var steps: [WhatMattersItem] = []
  private(set) var favoriteSchoolName: String?
  private(set) var coachSchool: FirstCoachSchool?
  private(set) var isLoaded = false
  private(set) var grade: Int?
  /// The athlete's pending invite, if one was sent.
  private(set) var invitation: FamilyInvitation?
  private(set) var isResending = false
  private(set) var resendOutcome: ResendOutcome?

  enum ResendOutcome: Equatable {
    case sent
    case failed(String)
  }

  @ObservationIgnored private var loadSequence = 0
  @ObservationIgnored private var loadedFamilyUnitId: String?

  private let service: any PendingAthleteManaging
  private let dashboardService: any DashboardManaging
  private let familyService: any FamilyManaging

  init(
    service: (any PendingAthleteManaging)? = nil, dashboardService: (any DashboardManaging)? = nil,
    familyService: (any FamilyManaging)? = nil
  ) {
    self.familyService = familyService ?? FamilyServiceImpl(supabaseManager: .shared)
    self.service = service ?? PendingAthleteServiceImpl(supabaseManager: .shared)
    self.dashboardService = dashboardService ?? DashboardServiceImpl(supabaseManager: .shared)
  }

  var heading: String { FirstRunCopy.pendingStepsHeading(athleteFirstName: athleteFirstName, grade: grade) }
  var note: String { FirstRunCopy.pendingStepsNote(athleteFirstName: athleteFirstName) }

  /// Only the newest request writes, and a switch to another family drops the previous family's card at once.
  func load(familyUnitId: String?, referenceDate: Date = .now) async {
    loadSequence += 1
    let sequence = loadSequence
    if loadedFamilyUnitId != familyUnitId { clear() }
    loadedFamilyUnitId = familyUnitId
    guard let familyUnitId else { return }

    async let schoolsRead = readSchools(familyUnitId: familyUnitId)
    async let invitationRead = readInvitation(familyUnitId: familyUnitId)
    let athlete = await readAthlete(familyUnitId: familyUnitId, referenceDate: referenceDate)
    let schools = await schoolsRead
    let invite = await invitationRead

    guard sequence == loadSequence, !Task.isCancelled else { return }
    if case .success(let athlete) = athlete {
      // Steps belong to a grade, so old ones only stand in while the grade is the same.
      steps = athlete.steps ?? (athlete.grade == grade ? steps : [])
      athleteFirstName = athlete.firstName
      grade = athlete.grade
    }
    if case .success(let invite) = invite { invitation = invite }
    if case .success(let schools) = schools {
      favoriteSchoolName = schools.favoriteSchoolName
      coachSchool = schools.coachSchool
    }
    isLoaded = true
  }

  /// The invite to show this parent. Only its sender can resend one, so the other parent's expired invite helps
  /// nobody and this parent needs to send a new one.
  func invitation(for userId: String) -> FamilyInvitation? {
    invitation.flatMap { $0.isExpired && $0.invitedBy != userId ? nil : $0 }
  }

  func resendInvite() async {
    guard let invitation, !isResending else { return }
    let familyUnitId = loadedFamilyUnitId
    isResending = true
    resendOutcome = nil
    defer { isResending = false }
    do {
      try await familyService.resendInvitation(id: invitation.id)
      guard familyUnitId == loadedFamilyUnitId else { return }
      resendOutcome = .sent
      // Resending replaces the invite, so the old id is gone.
      await load(familyUnitId: familyUnitId)
    } catch {
      logger.error("resend invite failed: \(error.localizedDescription, privacy: .public)")
      guard familyUnitId == loadedFamilyUnitId else { return }
      resendOutcome = .failed(FamilyError.userMessage(
        for: error, fallback: String(localized: "Couldn't resend the invite. Please try again.")))
    }
  }

  private func clear() {
    athleteFirstName = nil
    grade = nil
    invitation = nil
    resendOutcome = nil
    steps = []
    favoriteSchoolName = nil
    coachSchool = nil
    isLoaded = false
  }

  private struct Athlete {
    let firstName: String?
    let grade: Int?
    /// nil when the task catalog could not be read.
    let steps: [WhatMattersItem]?
  }

  private func readAthlete(familyUnitId: String, referenceDate: Date) async -> Result<Athlete, any Error> {
    await reading("athlete") {
      let pending = try await service.fetchPendingAthlete(familyUnitId: familyUnitId)
      let grade = PendingAthleteSteps.grade(graduationYear: pending?.graduationYear, referenceDate: referenceDate)
      guard let grade else { return Athlete(firstName: pending?.athleteFirstName, grade: nil, steps: []) }
      let catalog = await reading("steps") { try await service.fetchTaskCatalog(gradeLevel: grade) }
      return Athlete(
        firstName: pending?.athleteFirstName, grade: grade,
        steps: (try? catalog.get()).map { PendingAthleteSteps.steps(from: $0, grade: grade) })
    }
  }

  private func readInvitation(familyUnitId: String) async -> Result<FamilyInvitation?, any Error> {
    await reading("invite") {
      try await familyService.fetchPendingInvitations().first {
        $0.familyUnitId == familyUnitId && $0.memberRole == .player
      }
    }
  }

  private func readSchools(familyUnitId: String) async -> Result<FirstRunSignals, any Error> {
    await reading("school") {
      try await dashboardService.fetchFirstRunSignals(familyUnitId: familyUnitId)
    }
  }

  private func reading<Value>(_ part: String, _ read: () async throws -> Value) async -> Result<Value, any Error> {
    do {
      return .success(try await read())
    } catch {
      logger.error(
        "pending athlete \(part, privacy: .public) failed (non-fatal): \(error.localizedDescription, privacy: .public)")
      return .failure(error)
    }
  }
}
