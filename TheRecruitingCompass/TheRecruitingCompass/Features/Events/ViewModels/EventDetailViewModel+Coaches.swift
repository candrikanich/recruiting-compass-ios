import Foundation
import OSLog

private let logger = Logger(subsystem: "com.chrisandrikanich.TheRecruitingCompass", category: "EventCoaches")

/// The coaches at an event, from its own school and every saved school on its list, and the meetings logged with
/// them. Mirrors web `useEventCoaches.ts` and `useEventQuickLog.ts`.
extension EventDetailViewModel {
  enum CoachesState { case loading, ready, failed }

  /// The event's own family, which stays right after a parent switches athlete.
  var familyUnitId: String? { event?.familyUnitId ?? familyManager.resolvedFamilyUnitId }

  /// Kept on the list even if their school has since been taken off the event.
  var coachesAtEvent: [Coach] {
    let presentIds = Set(event?.coachesPresent ?? [])
    return familyCoaches.filter { presentIds.contains($0.id) }
  }

  /// The coaches of the event's own school.
  var schoolCoaches: [Coach] {
    familyCoaches.filter { $0.schoolId == event?.schoolId }
  }

  var hasUnsavedSchools: Bool { listedSchools.contains { $0.schoolId == nil } }

  /// Every school a coach can be added from, even one with no coaches left to add.
  var schoolChoices: [SchoolCoaches] {
    let presentIds = Set(event?.coachesPresent ?? [])
    let schoolIds = Set(([event?.schoolId] + listedSchools.map(\.schoolId)).compactMap(\.self)).subtracting([""])
    return schoolIds
      .map { id in
        SchoolCoaches(
          id: id, name: schoolNames[id] ?? String(localized: "School"),
          coaches: familyCoaches.filter { $0.schoolId == id && !presentIds.contains($0.id) })
      }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  // MARK: - Loading

  func loadCoaches() async {
    if coachesState == .failed { coachesState = .loading }
    do {
      let familyId = try FamilyUnitID.require(familyUnitId)
      async let listed = eventsService.fetchListedSchools(eventId: eventId)
      async let coaches = eventsService.fetchCoaches(familyUnitId: familyId)
      async let schools = eventsService.fetchSchools(familyUnitId: familyId)
      let (newListed, newCoaches, newSchools) = try await (listed, coaches, schools)
      listedSchools = newListed
      familyCoaches = newCoaches
      schoolNames = Dictionary(newSchools.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
      coachesState = .ready
    } catch is CancellationError {
      return
    } catch let error as URLError where error.code == .cancelled {
      return
    } catch {
      logger.error("Failed to load coaches: \(error.localizedDescription)")
      coachesState = .failed
    }
  }

  func loadMeetings() async {
    do {
      contacts = try await eventsService.fetchContacts(eventId: eventId)
      metCoachIds.formUnion(contacts.filter(\.type.isMeeting).compactMap(\.coachId))
    } catch {
      // Only the notes and follow-ups beside each coach depend on this.
      logger.error("Failed to load the meetings logged at an event: \(error.localizedDescription)")
    }
  }

  // MARK: - Following up

  /// When each coach was last written to after the event began.
  var followUpsSent: [String: Date] {
    event.map { EventContact.followUpsSent(contacts, eventStart: $0.startDate) } ?? [:]
  }

  /// A call logged before the event isn't a reason to thank them for it.
  func canFollowUp(with coach: Coach) -> Bool {
    guard let event else { return false }
    return event.startDate.prefix(10) <= LocalDateString.today() && metCoachIds.contains(coach.id)
  }

  func startFollowUp(with coach: Coach) {
    guard !writeGate.blocksWrite(), let event else { return }
    // Thanks for having me only suits the staff of the school that ran the camp.
    let ranTheCamp = event.type == EventType.camp.rawValue && event.schoolId == coach.schoolId
    followUp = QuickCommunicationContext(
      coach: coach, schoolName: schoolNames[coach.schoolId],
      event: EventMessage(eventId: event.id, purpose: .thanks(ranTheCamp ? .camp : .event)))
  }

  // MARK: - Who's here

  func addCoach(id: String) async {
    await saveCoaches(
      done: String(localized: "Coach added"), failed: String(localized: "Failed to add coach. Please try again.")
    ) { $0.contains(id) ? $0 : $0 + [id] }
  }

  func removeCoach(id: String) async {
    await saveCoaches(
      done: String(localized: "Coach removed"), failed: String(localized: "Failed to remove coach. Please try again.")
    ) { $0.filter { $0 != id } }
  }

  func startNewCoach(at school: SchoolCoaches) {
    guard !writeGate.blocksWrite() else { return }
    newCoachSchool = school
  }

  func addCreatedCoach(_ coach: Coach) async {
    newCoachSchool = nil
    familyCoaches.append(coach)
    await addCoach(id: coach.id)
  }

  /// One at a time: each save sends the whole list, so two at once would undo each other.
  private func saveCoaches(done: String, failed: String, change: ([String]) -> [String]) async {
    guard !isUpdatingCoaches else { return }
    isUpdatingCoaches = true
    defer { isUpdatingCoaches = false }
    guard await !writeGate.blocksWrite(), let event else { return }
    let current = event.coachesPresent ?? []
    let changed = change(current)
    guard changed != current else { return }
    do {
      self.event = try await eventsService.updateEvent(id: eventId, request: EventUpdateRequest(coachesPresent: changed))
      hapticSuccessTrigger += 1
      showSuccess(done)
    } catch {
      await reportWriteFailure(error, fallback: failed)
      hapticErrorTrigger += 1
    }
  }

  // MARK: - Logging

  /// Every interaction belongs to a school, so an event without one has nowhere to log to.
  var canLogInteraction: Bool {
    event?.schoolId?.isEmpty == false
  }

  /// About one coach, or the event's own school in general.
  func startQuickLog(with coach: Coach? = nil) {
    guard !writeGate.blocksWrite() else { return }
    openQuickLog(with: coach)
  }

  /// Always starts blank: notes typed about one coach must never be saved against another.
  func openQuickLog(with coach: Coach? = nil) {
    interactionData = InteractionData(coachId: coach?.id)
    interactionCoach = coach
    showQuickLogSheet = true
  }

  func logInteraction() async {
    // Logged by whoever is signed in, even when a parent is viewing the athlete's event; the database refuses otherwise.
    guard !isLoggingInteraction, let userId, let loggedBy = authManager.user?.id else { return }
    guard let event, interactionCoach != nil || canLogInteraction else { return }
    let coach = interactionCoach
    await ViewModelHelpers.withLoading(set: { self.isLoggingInteraction = $0 }) {
      do {
        var request = try InteractionCreateRequest(
          schoolId: coach?.schoolId ?? event.schoolId,
          coachId: coach?.id ?? interactionData.coachId,
          eventId: eventId,
          type: interactionData.type,
          direction: interactionData.direction,
          occurredAt: min(DateFormatting.parseDateOnly(event.startDate) ?? .now, .now),
          subject: "Interaction at \(event.name)",
          content: interactionData.notes,
          sentiment: interactionData.sentiment,
          loggedBy: loggedBy,
          familyUnitId: familyUnitId
        )
        request.id = interactionRetryID
        try await eventsService.createInteraction(request)
        if interactionData.type.isMeeting, let coachId = request.coachId { metCoachIds.insert(coachId) }
        showQuickLogSheet = false
        hapticSuccessTrigger += 1
        showSuccess(String(localized: "Interaction logged"))
        logger.info("Interaction logged for event: \(self.eventId)")

        // Both possible fetch scopes of the Interactions list are cached.
        await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForAthlete(userId: userId))
        await InMemoryCache.shared.remove(forKey: ListCacheKeys.interactionsForFamily(familyUnitId: request.familyUnitId))
      } catch let error as FamilyUnitID.MissingError {
        errorMessage = error.errorDescription
      } catch {
        await reportWriteFailure(error, fallback: String(localized: "Failed to log interaction. Please try again."))
        hapticErrorTrigger += 1
      }
    }
  }
}
