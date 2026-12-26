import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "DeadlinesListViewModel")

/// Unified Deadlines timeline: merges family-scoped `user_deadlines` rows
/// with the athlete's NCAA recruiting-calendar milestones
/// (`RecruitingCalendar.upcomingMilestones`) into one chronological list,
/// mirroring web's `useDeadlines`/`useRecruitingDeadlines` composables.
@Observable
@MainActor
final class DeadlinesListViewModel {

  nonisolated deinit {}

  // MARK: - State

  private(set) var deadlines: [Deadline] = []
  private(set) var milestones: [CalendarMilestone] = []
  private(set) var schools: [School] = []
  private(set) var isLoading = false
  /// The last load failed. A failed delete sets `errorMessage` instead; a failed save is shown in its form.
  private(set) var loadFailed = false
  private(set) var isLoadingSchools = false
  var errorMessage: String?
  /// Why the last save was refused, when the plan is why. Shown in the form, which stays open.
  private(set) var saveError: String?
  var writeGate = WriteGate()
  /// Whose dates are loaded, so switching athlete never shows one athlete's dates as another's.
  private var loadedOwner: Owner?

  // MARK: - Dependencies

  private let service: any DeadlinesManaging
  private let familyManager: FamilyManager
  private let authManager: any AuthManaging
  private let preferenceService: any PreferenceManaging

  /// The user whose deadlines/profile we read. Mirrors Events/Dashboard:
  /// when a parent is viewing an athlete, deadlines surface for the athlete.
  var targetUserId: String? {
    familyManager.selectedAthlete?.userId ?? authManager.user?.id
  }

  var familyUnitId: String? {
    familyManager.familyUnitId
  }

  struct Owner: Equatable {
    let familyUnitId: String?
    let userId: String?
  }

  var owner: Owner { Owner(familyUnitId: familyUnitId, userId: targetUserId) }

  init(
    service: (any DeadlinesManaging)? = nil,
    familyManager: FamilyManager? = nil,
    authManager: (any AuthManaging)? = nil,
    preferenceService: (any PreferenceManaging)? = nil
  ) {
    self.service = service ?? DeadlinesServiceImpl()
    self.familyManager = familyManager ?? .shared
    self.authManager = authManager ?? AuthManager.shared
    self.preferenceService = preferenceService ?? PreferenceServiceImpl(supabaseManager: .shared)
  }

  // MARK: - Derived (merged timeline)

  var unifiedDeadlines: [UnifiedDeadline] {
    DeadlinesMerge.unify(userDeadlines: deadlines, milestones: milestones)
  }

  private var todayISO: String {
    DeadlinesListViewModel.isoFormatter.string(from: .now)
  }

  private static let isoFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = TimeZone.current
    formatter.locale = Locale(identifier: "en_US_POSIX")
    return formatter
  }()

  // MARK: - Load

  func loadDeadlines() async {
    guard let familyUnitId else {
      logger.warning("No familyUnitId available for deadlines list")
      return
    }

    let owner = owner
    if loadedOwner != owner {
      deadlines = []
      milestones = []
    }
    loadedOwner = owner
    isLoading = true
    errorMessage = nil
    loadFailed = false
    defer { if loadedOwner == owner { isLoading = false } }

    do {
      let fetched = try await service.fetchDeadlines(familyUnitId: familyUnitId)
      guard loadedOwner == owner else { return }
      deadlines = fetched
    } catch {
      guard loadedOwner == owner else { return }
      logger.error("Failed to load deadlines: \(error.localizedDescription)")
      loadFailed = true
    }

    await loadMilestones(for: owner)
  }

  /// Loads the target athlete's sport/gender/graduation year from player
  /// preferences and resolves the NCAA milestone side of the unified list.
  /// Errors are tolerated (leaves `milestones` empty) — the page still shows
  /// user deadlines even if the calendar lookup fails.
  private func loadMilestones(for owner: Owner) async {
    guard let userId = owner.userId else { return }
    do {
      let details: PlayerDetails? = try await preferenceService.fetchPreferences(category: .player, userId: userId)
      guard loadedOwner == owner else { return }
      milestones = RecruitingCalendar.upcomingMilestones(
        todayISO,
        sport: details?.primarySport,
        division: "D1",
        gender: details?.gender,
        graduationYear: details?.graduationYear,
        limit: 20
      )
    } catch {
      logger.debug("Could not load player profile for milestones: \(error.localizedDescription)")
    }
  }

  func loadSchools() async {
    guard let familyUnitId else { return }
    isLoadingSchools = true
    defer { isLoadingSchools = false }
    do {
      let fetched = try await service.fetchSchools(familyUnitId: familyUnitId)
      guard familyUnitId == self.familyUnitId else { return }
      schools = fetched
    } catch {
      logger.error("Failed to load schools: \(error.localizedDescription)")
    }
  }

  func addDeadline(label: String, date: Date, category: DeadlineCategory, schoolId: String? = nil) async -> Bool {
    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }
    guard let userId = targetUserId, let familyUnitId else { return false }
    guard await canSave() else { return false }

    do {
      let request = DeadlineCreateRequest(
        userId: userId,
        familyUnitId: familyUnitId,
        label: trimmed,
        deadlineDate: DeadlinesListViewModel.isoFormatter.string(from: date),
        category: category,
        schoolId: schoolId
      )
      let created = try await service.createDeadline(request)
      deadlines.append(created)
      return true
    } catch {
      logger.error("Failed to create deadline: \(error.localizedDescription)")
      saveError = await writeGate.explanation(for: error)
      return false
    }
  }

  func updateDeadline(
    id: String, label: String, date: Date, category: DeadlineCategory, schoolId: String? = nil
  ) async -> Bool {
    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }
    guard let familyUnitId else { return false }
    guard await canSave() else { return false }

    do {
      let request = DeadlineUpdateRequest(
        label: trimmed,
        deadlineDate: DeadlinesListViewModel.isoFormatter.string(from: date),
        category: category,
        schoolId: schoolId
      )
      let updated = try await service.updateDeadline(id: id, familyUnitId: familyUnitId, request: request)
      if let index = deadlines.firstIndex(where: { $0.id == id }) {
        deadlines[index] = updated
      }
      return true
    } catch {
      logger.error("Failed to update deadline \(id): \(error.localizedDescription)")
      saveError = await writeGate.explanation(for: error)
      return false
    }
  }

  /// The save is made in a sheet, so a read-only plan is said there rather than in a notice behind it.
  private func canSave() async -> Bool {
    saveError = nil
    guard await writeGate.isStillReadOnly() else { return true }
    saveError = writeGate.noticeMessage
    return false
  }

  func removeDeadline(_ deadline: Deadline) async {
    guard let familyUnitId else { return }
    do {
      try await service.deleteDeadline(id: deadline.id, familyUnitId: familyUnitId)
      deadlines.removeAll { $0.id == deadline.id }
    } catch {
      logger.error("Failed to delete deadline \(deadline.id): \(error.localizedDescription)")
      errorMessage = await writeGate.explanation(for: error)
        ?? String(localized: "Failed to delete deadline. Please try again.")
    }
  }
}
