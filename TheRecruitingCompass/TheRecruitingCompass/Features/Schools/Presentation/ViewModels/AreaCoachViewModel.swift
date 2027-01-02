import Foundation
import Observation
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "AreaCoach")

/// Who recruits the athlete's area at one school: what the school card and coach page show, and the save.
/// Mirrors web `AreaCoachCard.vue` and `AreaCoachDialog.vue`.
@Observable
@MainActor
final class AreaCoachViewModel {
  nonisolated deinit {}

  /// What the school card has to show.
  enum CardState: Equatable {
    case saved(Coach)
    /// A coach is saved and the school's coaches are still loading.
    case loading
    /// A coach is saved but their details couldn't be loaded.
    case unavailable
    case empty
  }

  struct NextStep: Equatable {
    let why: String
    let action: String
  }

  private(set) var isSaving = false
  var failure: String?
  /// The school as read or saved here; the coach page's own copy can be older.
  private(set) var school: School?
  /// Nil when it couldn't be checked.
  private(set) var isSchoolContacted: Bool?
  /// With anyone at the school, newest first. Nil when they couldn't be loaded.
  private(set) var interactions: [Interaction]?

  /// The host screen's gate, so a read-only notice shows where the athlete is.
  let writeGate: WriteGate
  private let schoolsService: any SchoolsManaging
  private let coachesService: any CoachesManaging
  private let contactService: SchoolContactService
  private let cache: (any CacheManaging)?
  private let familyUnitId: () -> String?
  private let today: () -> String
  private let announce: (String) -> Void

  init(
    writeGate: WriteGate,
    schoolsService: (any SchoolsManaging)? = nil,
    coachesService: (any CoachesManaging)? = nil,
    contactService: SchoolContactService = SchoolContactService(),
    cache: (any CacheManaging)? = nil,
    familyUnitId: @escaping @MainActor () -> String? = { FamilyManager.shared.familyUnitId },
    today: @escaping () -> String = { LocalDateString.today() },
    announce: @escaping (String) -> Void = { AccessibilityNotification.Announcement($0).post() }
  ) {
    self.writeGate = writeGate
    self.schoolsService = schoolsService ?? SchoolsServiceImpl(supabaseManager: .shared)
    self.coachesService = coachesService ?? CoachesServiceImpl(supabaseManager: .shared)
    self.contactService = contactService
    self.cache = cache
    self.familyUnitId = familyUnitId
    self.today = today
    self.announce = announce
  }

  static func cardState(areaCoachId: String?, coaches: [Coach], isLoading: Bool) -> CardState {
    guard let areaCoachId else { return .empty }
    if let coach = coaches.first(where: { $0.id == areaCoachId }) { return .saved(coach) }
    return isLoading ? .loading : .unavailable
  }

  // MARK: - Reading

  func loadSchool(id: String) async {
    guard let familyUnitId = familyUnitId() else { return }
    do {
      school = try await schoolsService.fetchSchool(id: id, familyUnitId: familyUnitId)
    } catch {
      logger.error("Load school for the area coach failed: \(error.localizedDescription)")
    }
  }

  /// This school's coaches, or nil when they couldn't be loaded.
  func coaches(schoolId: String) async -> [Coach]? {
    do {
      return try await coachesService.fetchCoaches(schoolIds: [schoolId])
    } catch {
      logger.error("Load coaches for the area coach failed: \(error.localizedDescription)")
      return nil
    }
  }

  func loadContacts(schoolId: String) async {
    async let contacted = contactService.isContacted(schoolId: schoolId)
    do {
      interactions = try await coachesService.fetchInteractions(schoolId: schoolId, limit: 500)
        .sorted { $0.displayDate > $1.displayDate }
    } catch {
      logger.error("Load contacts for the area coach failed: \(error.localizedDescription)")
      interactions = nil
    }
    isSchoolContacted = await contacted
  }

  /// What to write to the saved coach next. Nil when there's nothing particular to suggest, or the
  /// past contacts couldn't be loaded.
  func nextStep(for coach: Coach, saved: SavedAreaCoach) -> NextStep? {
    guard let interactions else { return nil }
    let contacts = interactions.filter { $0.coachId == coach.id }.map {
      CoachContact(type: $0.type, direction: $0.direction, date: LocalDateString.today(now: $0.displayDate))
    }
    let goal = MessageGoal.suggested(
      today: today(), contacts: contacts, events: [],
      areaCoach: AreaCoachState.of(
        areaCoachId: saved.coachId, source: saved.source?.rawValue, coachId: coach.id,
        isSchoolContacted: isSchoolContacted))
    switch goal {
    case .intro:
      return NextStep(
        why: String(localized: "You haven't logged any contact with \(coach.firstName) yet."),
        action: String(localized: "Introduce yourself"))
    case .reply:
      return NextStep(
        why: String(localized: "\(coach.firstName) wrote back, so follow up instead of introducing yourself again."),
        action: String(localized: "Write a follow-up"))
    case .areaCoach, .update, .invite, .thanks:
      return nil
    }
  }

  // MARK: - Saving

  /// Saves the answer, or clears it with nil. Returns the updated school, or nil with `failure` set
  /// (or the read-only notice showing). Either result is said to VoiceOver here, for every screen.
  func save(_ coach: SavedAreaCoach?, schoolId: String, coachName: String?) async -> School? {
    guard !isSaving else { return nil }
    isSaving = true
    defer { isSaving = false }
    failure = nil
    guard await !writeGate.blocksWrite() else { return nil }
    do {
      let updated = try await schoolsService.updateAreaCoach(id: schoolId, coach: coach)
      school = updated
      let cacheToUse = cache ?? InMemoryCache.shared
      await cacheToUse.remove(forKey: "school:\(schoolId)")
      await cacheToUse.remove(forKey: ListCacheKeys.schools(familyUnitId: updated.familyUnitId))
      announce(coach == nil
        ? String(localized: "Area coach cleared")
        : String(localized: "\(coachName ?? "") saved as your area coach"))
      return updated
    } catch {
      logger.error("Save area coach failed: \(error.localizedDescription)")
      let fallback = coach == nil
        ? String(localized: "Couldn't clear this coach. Try again in a moment.")
        : String(localized: "Couldn't save this coach. Check your connection and try again.")
      let message = await writeGate.explanation(for: error) ?? fallback
      failure = message
      announce(message)
      return nil
    }
  }
}
