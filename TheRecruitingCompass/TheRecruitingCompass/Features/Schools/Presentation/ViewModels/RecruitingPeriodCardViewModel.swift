import Foundation
import Observation
import OSLog

private let logger = Logger(
  subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "RecruitingPeriodCardViewModel")

/// Whose recruiting period the card is about.
enum PeriodAthleteSource: Equatable {
  /// The family is still being read, so we can't say yet.
  case resolving
  /// The family couldn't be read.
  case unreadable
  /// Nil when there is no athlete: nothing is read, and the viewer's own details are never used instead.
  case athlete(userId: String?)

  static func resolve(
    role: UserRole?, ownId: String?, selectedAthleteUserId: String?,
    membership: FamilyMembershipStatus, didFamilyReadFail: Bool
  ) -> PeriodAthleteSource {
    if let userId = ShareCardAthleteName.userId(
      role: role, ownId: ownId, selectedAthleteUserId: selectedAthleteUserId) {
      return .athlete(userId: userId)
    }
    if didFamilyReadFail { return .unreadable }
    return membership == .unknown ? .resolving : .athlete(userId: nil)
  }
}

@Observable
@MainActor
final class RecruitingPeriodCardViewModel {
  nonisolated deinit {}

  enum Phase: Equatable {
    case loading, failed
    case loaded(PeriodAthlete, [ContactWindowRule])
  }

  /// The card's own answers. Never saved.
  var pickedGender: String?
  var pickedSubdivision: FootballSubdivision?

  private var shownSource: PeriodAthleteSource?
  /// The last answer for `shownSource`. A read writes it only when it finishes, so a cancelled one changes nothing.
  private var answer = Phase.loading
  private var latestRequest = 0
  /// The newest read that has answered. It and older ones may no longer write.
  private var answeredRequest = 0
  private var reading: Set<Int> = []

  private let preferenceService: any PreferenceManaging
  private let makeContactWindowService: @Sendable () -> any ContactWindowServicing

  init(
    preferenceService: any PreferenceManaging,
    makeContactWindowService: @escaping @Sendable () -> any ContactWindowServicing
  ) {
    self.preferenceService = preferenceService
    self.makeContactWindowService = makeContactWindowService
  }

  /// Only ever the details of the athlete asked about, so nothing lingers from the previous one.
  func phase(for source: PeriodAthleteSource) -> Phase {
    switch source {
    case .resolving: .loading
    case .unreadable: .failed
    case .athlete: source == shownSource ? shownPhase : .loading
    }
  }

  /// Reading again after a failure shows progress, with the failure kept underneath until a read answers.
  private var shownPhase: Phase {
    answer == .failed && reading.contains { $0 > answeredRequest } ? .loading : answer
  }

  func load(_ source: PeriodAthleteSource) async {
    guard case .athlete(let userId) = source else { return }
    latestRequest += 1
    let request = latestRequest
    if source != shownSource {
      shownSource = source
      answer = .loading
      answeredRequest = request - 1
      clearPicks()
    }
    reading.insert(request)
    defer { reading.remove(request) }

    // A new service each time, so Try again reads the rules again instead of a cached failure. With no athlete
    // there is no date to work out.
    let contactWindows = userId == nil ? nil : makeContactWindowService()
    async let rules = (try? await contactWindows?.fetchRules()) ?? []
    do {
      var details: PlayerDetails?
      if let userId {
        details = try await preferenceService.fetchPreferences(category: .player, userId: userId)
      }
      let athlete = PeriodAthlete(
        sport: details?.primarySport, gender: details?.gender, graduationYear: details?.graduationYear)
      let loadedRules = await rules
      guard takesAnswer(request) else { return }
      if case .loaded(let previous, _) = answer,
         previous.sport != athlete.sport || previous.gender != athlete.gender {
        clearPicks()
      }
      answer = .loaded(athlete, loadedRules)
    } catch {
      logger.error("Failed to load athlete details: \(error.localizedDescription)")
      guard takesAnswer(request) else { return }
      // A refresh that fails keeps what this athlete already showed, unless that was "no sport": they may have
      // just saved one, and the card can't tell.
      if case .loaded(let shown, _) = answer,
         let sport = shown.sport, RecruitingCalendar.appSports.contains(sport) { return }
      answer = .failed
    }
  }

  /// False for a cancelled read, and for one older than an answer already taken or than a change of athlete.
  private func takesAnswer(_ request: Int) -> Bool {
    guard !Task.isCancelled, request > answeredRequest else { return false }
    answeredRequest = request
    return true
  }

  private func clearPicks() {
    pickedGender = nil
    pickedSubdivision = nil
  }
}
