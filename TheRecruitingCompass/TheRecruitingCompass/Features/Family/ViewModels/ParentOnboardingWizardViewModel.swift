import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "ParentOnboardingWizard")

@Observable
@MainActor
final class ParentOnboardingWizardViewModel {

  nonisolated deinit {}

  var playerFirstName: String = ""
  var playerLastName: String = ""
  var playerSport: String = ""
  var playerPosition: String = ""
  var playerGraduationYear: Int?
  /// COPPA gate; persisted into PendingPlayerDetails.playerDob so the invited
  /// player can be prefilled with it at signup.
  /// Nil until the parent picks one: an assumed date would decide the athlete's age for them.
  var playerDateOfBirth: Date?

  var inviteEmail: String = ""

  /// Family code for "share your family code" (loaded lazily by InviteAthleteView).
  var familyCode: String?
  var isLoadingFamilyCode = false

  var isLoading = false
  /// Dedicated re-entry guard: `isLoading` is shared with sendInvite, which must not block Finish.
  private var isFinishing = false
  var errorMessage: String?
  var successMessage: String?
  var showSuccessToast = false
  var didComplete = false

  var sports: [String] { FamilyConstants.Sports.all }
  /// Positions limited to the selected sport (matches web); empty when no sport selected.
  var positionsForSport: [String] {
    guard !playerSport.isEmpty,
          let positions = OnboardingConstants.sportPositions[playerSport] else {
      return []
    }
    return positions
  }
  var graduationYears: [Int] {
    GradeLevelHelper.allowedGraduationYears
  }

  private let familyService: any FamilyManaging
  private let authManager: any AuthManaging
  private let onboardingService: any OnboardingManaging

  // No explicit timeZone: DatePicker's underlying Date represents local midnight for the
  // selected calendar day, so formatting must use the device's local timezone too (matching
  // COPPAHelper's parser) — forcing GMT here shifts the day for any device not on UTC.
  private var playerDateOfBirthString: String? {
    playerDateOfBirth.map { COPPAHelper.makeDateOfBirthFormatter().string(from: $0) }
  }

  var isPlayerUnderAge: Bool {
    guard let dob = playerDateOfBirthString else { return false }
    return COPPAHelper.isUnderAge(dob)
  }

  var isPlayerDetailsValid: Bool {
    missingDetails.isEmpty && !isPlayerUnderAge
  }

  private var missingDetails: [String] {
    [
      playerDateOfBirth == nil ? "date of birth" : nil,
      playerGraduationYear == nil ? "graduation year" : nil,
      playerSport.isEmpty ? "primary sport" : nil
    ].compactMap { $0 }
  }

  /// Why "Get started" is disabled, in web's words (`dashboardBlocker` in pages/onboarding/parent.vue). Nil when
  /// nothing is missing; an under-13 date is explained on the field itself.
  var missingDetailsMessage: String? {
    guard !missingDetails.isEmpty else { return nil }
    let list = missingDetails.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    return "Enter your athlete's \(list) to continue"
  }

  var isInviteStepValid: Bool {
    let email = inviteEmail.trimmingCharacters(in: .whitespaces)
    return email.contains("@") && email.contains(".")
  }

  /// The family to invite into. Nil during onboarding, where the parent has only the one they just made.
  private let familyUnitId: String?

  init(
    familyUnitId: String? = nil,
    familyService: (any FamilyManaging)? = nil,
    authManager: (any AuthManaging)? = nil,
    onboardingService: (any OnboardingManaging)? = nil
  ) {
    self.familyUnitId = familyUnitId
    self.familyService = familyService ?? FamilyServiceImpl(supabaseManager: .shared)
    self.authManager = authManager ?? AuthManager.shared
    self.onboardingService = onboardingService ?? OnboardingServiceImpl(supabaseManager: .shared)
  }

  /// Safe to call from every appearance of the wizard: OnboardingAnalytics reports once per user.
  func trackOnboardingStarted() {
    OnboardingAnalytics.onboardingStarted(user: authManager.user)
  }

  func onSportChange() {
    playerPosition = ""
  }

  /// The family-required gate guarantees a family before onboarding, so this only reads it; it never creates one.
  func loadFamilyCode() async {
    isLoadingFamilyCode = true
    defer { isLoadingFamilyCode = false }
    do {
      familyCode = try await existingFamily().familyCode
    } catch {
      logger.error("loadFamilyCode failed: \(error.localizedDescription, privacy: .public) — full error: \(String(describing: error), privacy: .private)")
      familyCode = nil
      errorMessage = "Couldn't load your Family Code. Check your connection and try again."
    }
  }

  private func existingFamily() async throws -> FamilyUnit {
    let family: FamilyUnit? = if let familyUnitId {
      try await familyService.getFamilyUnit(id: familyUnitId)
    } else if let userId = authManager.user?.id {
      try await familyService.getFamilyUnit(forUserId: userId)
    } else {
      nil
    }
    guard let family else {
      throw FamilyError.serverError("We couldn't find your family. Please sign out and back in.")
    }
    return family
  }

  private var pendingPlayerDetails: PendingPlayerDetails {
    let first = playerFirstName.trimmingCharacters(in: .whitespaces)
    let lastTrimmed = playerLastName.trimmingCharacters(in: .whitespaces)
    return PendingPlayerDetails(
      firstName: first,
      lastName: lastTrimmed,
      sport: playerSport.isEmpty ? nil : playerSport,
      position: playerPosition.isEmpty ? nil : playerPosition,
      graduationYear: playerGraduationYear,
      playerDob: playerDateOfBirthString
    )
  }

  /// Single onboarding step (matches production web: create family, save player details, straight to
  /// dashboard — no invite step, no schools-recommendation step). Inviting the athlete happens later,
  /// from the dashboard's ParentDayOneCard (InviteAthleteView).
  func finishOnboarding() async {
    guard isPlayerDetailsValid, !isFinishing else { return }

    isFinishing = true
    // After a successful finish the wizard is leaving: stay latched: the wizard is
    // leaving, so Finish can't be tapped again while resolveExit's read is in flight.
    defer { if !didComplete { isFinishing = false } }
    isLoading = true
    errorMessage = nil
    defer { isLoading = false }

    do {
      let family = try await existingFamily()
      try await familyService.savePlayerDetails(familyId: family.id, details: pendingPlayerDetails)
      familyCode = family.familyCode

      // Matches web's savePlayerDetails(): a failure here is logged but never blocks
      // reaching the dashboard — the shared onboarding_complete flag is best-effort.
      if let userId = authManager.user?.id {
        do {
          try await onboardingService.completeOnboarding(
            userId: userId,
            assessment: .defaultForOnboarding,
            startingPhase: OnboardingAssessment.startingPhase(for: .defaultForOnboarding, graduationYear: nil)
          )
        } catch {
          logger.error("completeOnboarding failed during parent onboarding: \(error.localizedDescription, privacy: .public)")
        }
      }

      didComplete = true
      OnboardingAnalytics.onboardingComplete(role: .parent)
    } catch {
      logger.error("finishOnboarding failed: \(error.localizedDescription, privacy: .public) — full error: \(String(describing: error), privacy: .private)")
      errorMessage = FamilyError.userMessage(
        for: error, fallback: "Couldn't save your athlete's details. Check your connection and try again."
      )
    }
  }

  /// Where the parent goes when the wizard closes.
  enum ExitDestination: Equatable {
    case dashboard
    /// The first-run school step. `athleteUserId` is the connected athlete, nil while none has joined: the school
    /// is written to the family either way, and only the athlete's recommendations depend on it.
    case schoolStep(athleteUserId: String?)
  }

  private var hasResolvedExit = false

  /// The school step is offered once the details were saved, whether or not an athlete has joined; Cancel goes to
  /// the dashboard and no school is ever written. A failed members read just means no athlete id, so no
  /// recommendations, never a school filed anywhere but the family.
  /// Only the first report counts: the wizard reports both Cancel and completion, so a later one returns
  /// nil and must not finish onboarding twice or reroute a parent who already left.
  func resolveExit() async -> ExitDestination? {
    guard !hasResolvedExit else { return nil }
    hasResolvedExit = true

    guard didComplete else { return .dashboard }
    return .schoolStep(athleteUserId: await connectedAthlete()?.userId)
  }

  private func connectedAthlete() async -> FamilyMember? {
    do {
      let family = try await existingFamily()
      let members = try await familyService.fetchFamilyMembers(familyUnitId: family.id)
      return FirstRunCopy.connectedAthlete(in: members)
    } catch {
      logger.error("connectedAthlete failed: \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }

  func sendInvite() async {
    guard isInviteStepValid else {
      errorMessage = "Enter a valid email address"
      return
    }

    isLoading = true
    errorMessage = nil
    defer { isLoading = false }

    do {
      // The standalone dashboard invite flow (InviteAthleteView) never collects
      // playerFirstName/playerLastName — those are only set by the onboarding wizard's
      // player-details step, and are already persisted via finishOnboarding()'s
      // savePlayerDetails() call. Sending pendingPlayerDetails here with an empty
      // first_name trips the server's Zod min(1) check (400: "Too small...").
      let hasPlayerDetails = !playerFirstName.trimmingCharacters(in: .whitespaces).isEmpty
      try await familyService.sendEmailInvite(
        email: inviteEmail.trimmingCharacters(in: .whitespaces),
        role: "player",
        pendingPlayerDetails: hasPlayerDetails ? pendingPlayerDetails : nil,
        familyUnitId: familyUnitId
      )
      successMessage = "Invite sent to \(inviteEmail.trimmingCharacters(in: .whitespaces))!"
      showSuccessToast = true
      didComplete = true
    } catch {
      logger.error("sendInvite failed: \(error.localizedDescription, privacy: .public)")
      errorMessage = FamilyError.userMessage(for: error, fallback: "Couldn't send the invite. Check your connection and try again.")
    }
  }

}
