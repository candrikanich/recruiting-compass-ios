import XCTest
@testable import TheRecruitingCompass

/// Coaches from every school at an event, the meetings logged with them, and results for any sport.
@MainActor
final class EventCoachesTests: XCTestCase {
  nonisolated deinit {}

  private let service = MockEventsService()
  private let auth = MockAuthManager()

  private func coach(_ id: String, at schoolId: String) -> Coach {
    Coach(id: id, firstName: "Demo", lastName: id.uppercased(), schoolId: schoolId, createdAt: "", updatedAt: "")
  }

  private func loaded(type: String = "showcase", schoolId: String? = nil, present: [String]? = nil) async -> EventDetailViewModel {
    service.stubbedFetchedEvent = .mock(type: type, schoolId: schoolId, coachesPresent: present)
    let viewModel = EventDetailViewModel(
      eventsService: service, stepsService: MockEventStepsService(),
      familyManager: ParentViewingAthleteFixture.makeFamilyManager(authManager: auth), authManager: auth, eventId: "e1")
    await viewModel.loadAll()
    return viewModel
  }

  private func twoSchools() {
    service.stubbedSchools = [
      SchoolSummary(id: "s2", name: "Sample College", location: nil), SchoolSummary(id: "s1", name: "Demo State", location: nil)
    ]
    service.stubbedListedSchools = [ListedSchool(schoolId: "s2"), ListedSchool(schoolId: nil)]
    service.stubbedCoaches = [coach("a", at: "s1"), coach("b", at: "s2"), coach("c", at: "elsewhere")]
  }

  // MARK: - Who can be added

  func test_offersCoachesFromTheEventsSchoolAndItsList_byName() async {
    twoSchools()
    let viewModel = await loaded(schoolId: "s1")
    XCTAssertEqual(viewModel.schoolChoices.map(\.name), ["Demo State", "Sample College"])
    XCTAssertEqual(viewModel.schoolChoices.map { $0.coaches.map(\.id) }, [["a"], ["b"]])
    XCTAssertEqual(service.lastFetchCoachesFamilyUnitId, ParentViewingAthleteFixture.familyUnitId)
  }

  func test_presentCoach_isListed_notOffered_evenAfterTheirSchoolIsRemoved() async {
    twoSchools()
    let viewModel = await loaded(present: ["b", "c"])
    XCTAssertEqual(viewModel.coachesAtEvent.map(\.id), ["b", "c"])
    XCTAssertEqual(viewModel.schoolChoices.map { $0.coaches.map(\.id) }, [[]])
  }

  func test_noSavedSchools_knowsWhetherSomeAreOnlyTypedIn() async {
    let empty = await loaded()
    XCTAssertTrue(empty.schoolChoices.isEmpty)
    XCTAssertFalse(empty.hasUnsavedSchools)
    service.stubbedListedSchools = [ListedSchool(schoolId: nil)]
    let typed = await loaded()
    XCTAssertTrue(typed.schoolChoices.isEmpty)
    XCTAssertTrue(typed.hasUnsavedSchools)
  }

  func test_choosingTheEventsSchool_savesIt_andOffersItsCoaches() async {
    twoSchools()
    service.stubbedListedSchools = []
    let viewModel = await loaded(type: "game")
    XCTAssertTrue(viewModel.schoolChoices.isEmpty)
    viewModel.openEditForm()
    viewModel.editData.schoolId = "s1"
    service.stubbedUpdatedEvent = .mock(type: "game", schoolId: "s1")
    await viewModel.updateEvent()
    XCTAssertEqual(service.lastUpdateEventRequest?.schoolId, "s1")
    XCTAssertEqual(viewModel.schoolChoices.map { $0.coaches.map(\.id) }, [["a"]])
  }

  func test_failedLoad_isNotShownAsNoCoaches_andRetries() async {
    service.shouldThrowFetchCoaches = true
    let viewModel = await loaded(schoolId: "s1")
    XCTAssertEqual(viewModel.coachesState, .failed)
    service.shouldThrowFetchCoaches = false
    await viewModel.loadCoaches()
    XCTAssertEqual(viewModel.coachesState, .ready)
  }

  func test_newCoach_isAddedToTheEvent() async {
    twoSchools()
    let viewModel = await loaded(schoolId: "s1")
    viewModel.startNewCoach(at: viewModel.schoolChoices[1])
    XCTAssertEqual(viewModel.newCoachSchool?.id, "s2")
    service.stubbedUpdatedEvent = .mock(schoolId: "s1", coachesPresent: ["new"])
    await viewModel.addCreatedCoach(coach("new", at: "s2"))
    XCTAssertNil(viewModel.newCoachSchool)
    XCTAssertEqual(service.lastUpdateEventRequest?.coachesPresent, ["new"])
    XCTAssertEqual(viewModel.coachesAtEvent.map(\.id), ["new"])
  }

  func test_secondChange_waitsForTheFirst() async {
    twoSchools()
    let viewModel = await loaded(schoolId: "s1", present: ["a", "b"])
    let (saves, release) = AsyncStream.makeStream(of: Void.self)
    service.updateGate = { for await _ in saves { break } }
    service.stubbedUpdatedEvent = .mock(schoolId: "s1", coachesPresent: ["b"])
    let first = Task { await viewModel.removeCoach(id: "a") }
    while service.updateEventCallCount == 0 { await Task.yield() }
    await viewModel.removeCoach(id: "b")
    release.finish()
    await first.value
    XCTAssertEqual(service.updateEventCallCount, 1)
    XCTAssertEqual(viewModel.event?.coachesPresent, ["b"])
  }

  // MARK: - Meetings

  func test_meeting_isSavedWithTheCoachsOwnSchoolAndTheEvent() async {
    twoSchools()
    let viewModel = await loaded(present: ["b"])
    viewModel.startQuickLog(with: viewModel.coachesAtEvent[0])
    await viewModel.logInteraction()
    let request = service.lastCreateInteractionRequest
    XCTAssertEqual([request?.schoolId, request?.coachId, request?.eventId], ["s2", "b", "e1"])
    XCTAssertEqual(viewModel.metCoachIds, ["b"])
  }

  func test_notesForOneCoach_neverCarryOverToAnother() async {
    twoSchools()
    let viewModel = await loaded(schoolId: "s1", present: ["a", "b"])
    viewModel.startQuickLog(with: viewModel.coachesAtEvent[0])
    viewModel.interactionData.notes = "Liked my turns"
    viewModel.showQuickLogSheet = false
    viewModel.startQuickLog(with: viewModel.coachesAtEvent[1])
    XCTAssertEqual(viewModel.interactionData.notes, "")
    viewModel.startQuickLog()
    XCTAssertNil(viewModel.interactionCoach)
    XCTAssertNil(viewModel.interactionData.coachId)
  }

  func test_messageAboutTheEvent_isNotAMeeting() async {
    service.stubbedContacts = [
      EventContact(coachId: "a", type: .email), EventContact(coachId: "b", type: .camp), EventContact(coachId: "c", type: .unknown),
      EventContact(coachId: nil, type: .inPersonVisit)
    ]
    let viewModel = await loaded()
    XCTAssertEqual(viewModel.metCoachIds, ["b"])
  }

  func test_loggingAnEmail_doesNotMarkTheCoachAsMet() async {
    twoSchools()
    let viewModel = await loaded(present: ["b"])
    viewModel.startQuickLog(with: viewModel.coachesAtEvent[0])
    viewModel.interactionData.type = .email
    await viewModel.logInteraction()
    XCTAssertEqual(service.createInteractionCallCount, 1)
    XCTAssertTrue(viewModel.metCoachIds.isEmpty)
  }

  // MARK: - Following up

  private func met(_ coachId: String) -> EventContact { EventContact(coachId: coachId, type: .inPersonVisit) }

  func test_followUp_isOfferedOnceTheEventStarts_toCoachesWhoWereMet() async {
    twoSchools()
    service.stubbedContacts = [met("a"), EventContact(coachId: "b", type: .email, direction: "outbound")]
    let started = await loaded(present: ["a", "b"])
    XCTAssertEqual(started.coachesAtEvent.filter(started.canFollowUp).map(\.id), ["a"])
    service.stubbedFetchedEvent = .mock(startDate: "2999-04-15", coachesPresent: ["a", "b"])
    await started.loadAll()
    XCTAssertFalse(started.coachesAtEvent.contains(where: started.canFollowUp))
  }

  func test_followUpSent_isTheLatestMessageToThem_afterTheEventBegan() {
    func wrote(_ coachId: String?, _ at: String, _ direction: String = "outbound", _ type: InteractionType = .email) -> EventContact {
      EventContact(coachId: coachId, type: type, direction: direction, occurredAt: at)
    }
    let sent = EventContact.followUpsSent([
      wrote("a", "2026-04-10T16:00:00Z"), wrote("a", "2026-04-17T16:00:00Z"), wrote("a", "2026-04-16T16:00:00.000Z"),
      wrote("b", "2026-04-10T16:00:00Z"), wrote("c", "2026-04-17T16:00:00Z", "inbound"),
      wrote("d", "2026-04-17T16:00:00Z", "outbound", .inPersonVisit), wrote(nil, "2026-04-17T16:00:00Z")
    ], eventStart: "2026-04-15")
    XCTAssertEqual(sent, ["a": ISO8601DateFormatter().date(from: "2026-04-17T16:00:00Z")!])
  }

  func test_onlyTheStaffWhoRanTheCamp_areThankedForHavingThem() async {
    twoSchools()
    service.stubbedContacts = [met("a"), met("b")]
    for (type, schoolId, expected) in [("camp", "s1", [ThanksFor.camp, .event]), ("camp", nil, [.event, .event]),
                                       ("showcase", "s1", [.event, .event])] as [(String, String?, [ThanksFor])] {
      let viewModel = await loaded(type: type, schoolId: schoolId, present: ["a", "b"])
      let purposes = viewModel.coachesAtEvent.map { coach in
        viewModel.startFollowUp(with: coach)
        return viewModel.followUp?.event?.purpose
      }
      XCTAssertEqual(purposes, expected.map { .thanks($0) }, type)
      XCTAssertEqual(viewModel.followUp?.schoolName, "Sample College")
    }
  }

  // MARK: - Results

  private func metric(_ id: String, minutesAgo: Double = 0) -> PerformanceMetric {
    PerformanceMetric(
      id: id, userId: "u", metricType: MetricType(rawValue: "event_time"), value: 112.4, unit: "", recordedDate: .now, eventId: "e1",
      verified: false, notes: nil, createdAt: .now.addingTimeInterval(-60 * minutesAgo), updatedAt: .now)
  }

  func test_swimmersTime_isSavedAsTypedAndAsSeconds() async {
    service.stubbedSport = "Swimming"
    service.stubbedCreatedMetric = metric("m1")
    let viewModel = await loaded()
    XCTAssertEqual(viewModel.sport, "Swimming")
    viewModel.startAddMetric()
    viewModel.newMetricData.metricType = MetricType(rawValue: "event_time")
    viewModel.newMetricData.valueText = "1:52.4"
    await viewModel.addMetric()
    let request = service.lastCreateMetricRequest
    let saved = [request?.metricType, request?.displayValue, request?.unit, request?.source]
    XCTAssertEqual(saved, ["event_time", "1:52.4", "", "Spring Showcase 2026"])
    XCTAssertEqual(request?.value, 112.4)
  }

  func test_unreadableResult_saysWhatToType_andKeepsIt() async {
    let viewModel = await loaded()
    viewModel.startAddMetric()
    viewModel.newMetricData.metricType = MetricType(rawValue: "event_time")
    viewModel.newMetricData.valueText = "quick"
    await viewModel.addMetric()
    XCTAssertEqual(viewModel.metricProblem, "Enter a time like 1:52.4 or 52.41.")
    XCTAssertEqual(viewModel.newMetricData.valueText, "quick")
    XCTAssertEqual(service.createMetricCallCount, 0)
  }

  func test_unit_followsTheMetric() {
    var data = NewMetricData()
    data.metricType = .velocity
    XCTAssertEqual(data.savedUnit, "mph")
    data.metricType = .sixtyTime
    XCTAssertEqual(data.savedUnit, "sec")
    data.metricType = .other
    data.unit = "ft"
    XCTAssertEqual(data.savedUnit, "ft")
  }

  func test_showsTheNewestFourResults() async {
    service.stubbedMetrics = (1...6).map { metric("m\($0)", minutesAgo: Double($0)) }.reversed()
    let viewModel = await loaded()
    XCTAssertEqual(viewModel.shownMetrics.map(\.id), ["m1", "m2", "m3", "m4"])
    XCTAssertEqual(viewModel.metrics.count, 6)
  }
}
