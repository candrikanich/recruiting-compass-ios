import XCTest
@testable import TheRecruitingCompass

private struct NoNcaaMatch: NcaaDatabaseManaging {
  func lookup(schoolName: String, collegeId: String?) async -> NcaaLookupResult? { nil }
}

@MainActor
final class EventSchoolsViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let service = MockEventSchoolsService()
  private let schools = MockSchoolsService()
  private let colleges = MockCollegeScorecardService()
  private let gate = WriteGate()

  private func loaded(familyUnitId: String? = "f1") async -> EventSchoolsViewModel {
    let sut = EventSchoolsViewModel(
      event: .demo(startDate: "2027-06-12", type: "camp", familyUnitId: familyUnitId), service: service,
      schoolsService: schools, ncaaDatabase: NoNcaaMatch(), userId: "u1")
    await sut.load()
    return sut
  }

  private func decoded(_ json: String) throws -> EventSchool {
    try JSONDecoder().decode(EventSchool.self, from: Data(json.utf8))
  }

  // MARK: - Reading rows

  func test_valuesFromANewerVersion_neverClaimASchoolWillBeThere() throws {
    let row = try decoded(#"{"id":"r1","school_name":"Demo State","attendance":"probably","priority":"someday"}"#)
    XCTAssertEqual(row.attendance, .unknown)
    XCTAssertNil(row.priority)
    XCTAssertEqual(row.summary, "Not sure if they'll be there")
  }

  func test_summary_showsStatusSourceAndDate() throws {
    let row = try decoded("""
      {"id":"r1","school_id":"s1","school":{"id":"s1","name":"Demo State"},"attendance":"expected",
       "attendance_source":"Flyer","attendance_checked_on":"2026-12-05","priority":"maybe"}
      """)
    XCTAssertEqual(row.name, "Demo State")
    XCTAssertEqual(row.summary, "Expected, not confirmed \u{00B7} Flyer \u{00B7} Checked Dec 5, 2026")
  }

  func test_attendanceDraft_keepsTheSavedDay() {
    let draft = AttendanceDraft(.fixture(name: "Demo State", checkedOn: "2026-12-05"))
    XCTAssertEqual(draft.checkedOn.map(DateFormatting.dateOnlyString), "2026-12-05")
  }

  func test_onlyEventsWithManySchools_haveAList() {
    XCTAssertEqual(["showcase", "camp", "tournament", "game", "official_visit"].map(EventSchools.hasList), [true, true, true, false, false])
  }

  // MARK: - Writing to coaches

  private func coach(_ id: String, at schoolId: String) -> Coach {
    Coach(id: id, firstName: "Demo", lastName: id, email: "coach@example.com", schoolId: schoolId, createdAt: "", updatedAt: "")
  }

  func test_schoolToContact_hasItsOwnCoaches_andTheirMessageKnowsTheEvent() async {
    service.rows = [
      .fixture(id: "r1", schoolId: "s1", name: "Demo State", attendance: .confirmed, priority: .contact),
      .fixture(id: "r2", schoolId: "s2", name: "Sample College", priority: .maybe)
    ]
    service.coaches = [coach("a", at: "s1"), coach("b", at: "s2")]
    let sut = await loaded()
    await sut.loadCoaches()
    XCTAssertEqual(service.familyIds, ["f1"])
    XCTAssertEqual(sut.rows.filter(sut.isToContact).map(\.id), ["r1"])
    let row = sut.rows[0]
    XCTAssertEqual(sut.coaches(at: row).map(\.id), ["a"])
    let message = sut.message(to: sut.coaches(at: row)[0], at: row)
    XCTAssertEqual(message.event, EventMessage(eventId: sut.event.id, purpose: .invite(.confirmed)))
    XCTAssertEqual(message.schoolName, "Demo State")
  }

  func test_coachesThatFailToLoad_leaveTheSchools_andRetry() async {
    service.rows = [.fixture(id: "r1", schoolId: "s1", name: "Demo State", priority: .contact)]
    service.coachesError = URLError(.notConnectedToInternet)
    let sut = await loaded()
    await sut.loadCoaches()
    XCTAssertEqual(sut.coachesState, .failed)
    XCTAssertEqual(sut.state, .ready)
    service.coachesError = nil
    await sut.loadCoaches()
    XCTAssertEqual(sut.coachesState, .ready)
  }

  func test_writingAhead_closesOnTheFirstDay() {
    for (today, hasStarted) in [("2027-06-11", false), ("2027-06-12", true), ("2027-06-13", true)] {
      let sut = EventSchoolsViewModel(
        event: .demo(startDate: "2027-06-12", type: "camp", familyUnitId: "f1"), service: service, schoolsService: schools,
        ncaaDatabase: NoNcaaMatch(), userId: "u1", today: { today })
      XCTAssertEqual(sut.hasStarted, hasStarted, today)
    }
  }

  // MARK: - Loading

  func test_load_noSchools_isReadyAndEmpty() async {
    let sut = await loaded()
    XCTAssertEqual(sut.state, .ready)
    XCTAssertTrue(sut.rows.isEmpty)
  }

  func test_load_putsSavedSchoolsFirst_thenByName_fromTheEventsFamily() async {
    service.rows = [
      .fixture(id: "a", name: "Alpha College"), .fixture(id: "b", schoolId: "s2", name: "Zeta College"),
      .fixture(id: "c", schoolId: "s1", name: "Beta College")
    ]
    let sut = await loaded()
    XCTAssertEqual(sut.rows.map(\.id), ["c", "b", "a"])
    XCTAssertEqual(service.familyIds, ["f1"])
  }

  func test_failedLoad_canBeRetried_andAFailedRefreshKeepsTheList() async {
    service.rows = [.fixture(name: "Demo State")]
    service.fetchError = URLError(.notConnectedToInternet)
    let sut = await loaded()
    XCTAssertEqual(sut.state, .failed)
    service.fetchError = nil
    await sut.load()
    XCTAssertEqual(sut.rows.count, 1)
    service.fetchError = URLError(.notConnectedToInternet)
    await sut.load()
    XCTAssertEqual(sut.rows.count, 1)
    XCTAssertNotNil(sut.problem)
  }

  func test_eventWithoutAFamily_savesNothing() async {
    let sut = await loaded(familyUnitId: nil)
    XCTAssertEqual(sut.state, .failed)
    let isAdded = await sut.add(SchoolChoice(schoolId: nil, name: "Demo State"), AttendanceDraft(checkedOn: nil), gate: gate)
    XCTAssertFalse(isAdded)
    XCTAssertEqual(service.writeCount, 0)
  }

  // MARK: - Adding

  func test_add_typedNameThatMatchesASavedSchool_linksIt() async {
    service.savedSchools = [SavedSchool(id: "s1", name: "The Demo University", website: nil)]
    let sut = await loaded()
    let isAdded = await sut.add(SchoolChoice(schoolId: nil, name: "  demo   university "), AttendanceDraft(checkedOn: nil), gate: gate)
    XCTAssertTrue(isAdded)
    XCTAssertEqual(sut.rows.map(\.schoolId), ["s1"])
  }

  func test_add_schoolAlreadyListed_saysSo_andAddsNothing() async {
    service.rows = [.fixture(name: "Demo State")]
    let sut = await loaded()
    let isAdded = await sut.add(SchoolChoice(schoolId: nil, name: "demo state"), AttendanceDraft(checkedOn: nil), gate: gate)
    XCTAssertFalse(isAdded)
    XCTAssertEqual(sut.problem, "demo state is already on this event's list.")
    XCTAssertEqual(service.writeCount, 0)
  }

  func test_add_whenARelativeJustAddedIt_showsTheirRow() async {
    let sut = await loaded()
    service.rows = [.fixture(schoolId: "s1", name: "Demo State")]
    let isAdded = await sut.add(SchoolChoice(schoolId: "s1", name: "Demo State"), AttendanceDraft(checkedOn: nil), gate: gate)
    XCTAssertFalse(isAdded)
    XCTAssertEqual(sut.rows.map(\.schoolId), ["s1"])
    XCTAssertEqual(sut.problem, "Demo State is already on this event's list.")
  }

  // MARK: - Priority

  func test_maybe_neverSavesATypedSchoolToTheSchoolList() async {
    service.rows = [.fixture(name: "Demo State")]
    let sut = await loaded()
    let isSaved = await sut.setPriority(.maybe, for: sut.rows[0], gate: gate)
    XCTAssertTrue(isSaved)
    XCTAssertEqual(schools.createSchoolCallCount, 0)
    XCTAssertNil(sut.rows[0].schoolId)
    let isCleared = await sut.setPriority(nil, for: sut.rows[0], gate: gate)
    XCTAssertTrue(isCleared)
    XCTAssertNil(sut.rows[0].priority)
  }

  func test_contact_savesATypedSchoolToTheSchoolList() async {
    service.rows = [.fixture(name: "Demo State")]
    schools.stubbedCreatedSchool = InboxFixtures.school(id: "new", name: "Demo State")
    let sut = await loaded()
    let isSaved = await sut.setPriority(.contact, for: sut.rows[0], gate: gate)
    XCTAssertTrue(isSaved)
    XCTAssertEqual(schools.createSchoolCallCount, 1)
    XCTAssertEqual(sut.rows[0].schoolId, "new")
    XCTAssertEqual(sut.rows[0].priority, .contact)
    XCTAssertEqual(sut.savedSchools.map(\.id), ["new"])
  }

  func test_contact_reusesASchoolARelativeSavedMeanwhile() async {
    service.rows = [.fixture(name: "Demo State")]
    let sut = await loaded()
    service.savedSchools = [SavedSchool(id: "s9", name: "Demo State", website: nil)]
    let isSaved = await sut.setPriority(.contact, for: sut.rows[0], gate: gate)
    XCTAssertTrue(isSaved)
    XCTAssertEqual(schools.createSchoolCallCount, 0)
    XCTAssertEqual(sut.rows[0].schoolId, "s9")
  }

  func test_contact_retriedAfterLinkingFailed_neverSavesTheSchoolTwice() async {
    service.rows = [.fixture(name: "Demo State")]
    schools.stubbedCreatedSchool = InboxFixtures.school(id: "new", name: "Demo State")
    let sut = await loaded()
    service.writeError = URLError(.notConnectedToInternet)
    let isSaved = await sut.setPriority(.contact, for: sut.rows[0], gate: gate)
    XCTAssertFalse(isSaved)
    service.writeError = nil
    service.savedSchools = [SavedSchool(id: "new", name: "Demo State", website: nil)]
    let isRetried = await sut.setPriority(.contact, for: sut.rows[0], gate: gate)
    XCTAssertTrue(isRetried)
    XCTAssertEqual(schools.createSchoolCallCount, 1)
    XCTAssertEqual(sut.rows[0].schoolId, "new")
  }

  // MARK: - Failures and removal

  func test_slowRefresh_neverReplacesANewerSave() async {
    service.rows = [.fixture(name: "Demo State")]
    let sut = await loaded()
    let (started, start) = AsyncStream<Void>.makeStream()
    let (released, release) = AsyncStream<Void>.makeStream()
    service.fetchGate = {
      start.finish()
      for await _ in released {}
    }
    let refresh = Task { await sut.load() }
    for await _ in started {}
    let isSaved = await sut.setPriority(.maybe, for: sut.rows[0], gate: gate)
    XCTAssertTrue(isSaved)
    release.finish()
    await refresh.value
    XCTAssertEqual(sut.rows.map(\.priority), [.maybe])
  }

  func test_failedChange_keepsTheRow_andSaysSo() async {
    service.rows = [.fixture(name: "Demo State", priority: .maybe)]
    let sut = await loaded()
    service.writeError = URLError(.notConnectedToInternet)
    let isSaved = await sut.setPriority(.skip, for: sut.rows[0], gate: gate)
    XCTAssertFalse(isSaved)
    XCTAssertEqual(sut.rows[0].priority, .maybe)
    XCTAssertEqual(sut.problem, "Couldn't update Demo State. Check your connection and try again.")
  }

  func test_updatingASchoolARelativeRemoved_saysSo_andDropsIt() async {
    service.rows = [.fixture(name: "Demo State")]
    let sut = await loaded()
    let row = sut.rows[0]
    service.rows = []
    let isSaved = await sut.saveAttendance(AttendanceDraft(row), for: row, gate: gate)
    XCTAssertFalse(isSaved)
    XCTAssertTrue(sut.rows.isEmpty)
    XCTAssertEqual(sut.problem, "Someone in your family already removed Demo State.")
  }

  func test_remove_worksEvenIfARelativeRemovedItFirst() async {
    service.rows = [.fixture(name: "Demo State")]
    let sut = await loaded()
    service.rows = []
    let isRemoved = await sut.remove(sut.rows[0], gate: gate)
    XCTAssertTrue(isRemoved)
    XCTAssertTrue(sut.rows.isEmpty)
    XCTAssertNil(sut.problem)
  }

  func test_readOnlyPlan_explains_andSavesNothing() async {
    service.rows = [.fixture(name: "Demo State")]
    let sut = await loaded()
    gate.isReadOnly = { true }
    let isSaved = await sut.setPriority(.maybe, for: sut.rows[0], gate: gate)
    XCTAssertFalse(isSaved)
    XCTAssertTrue(gate.isShowingNotice)
    XCTAssertNil(sut.problem)
    XCTAssertEqual(service.writeCount, 0)
  }

  // MARK: - Finding a school

  private func college(_ name: String, website: String? = nil) -> CollegeSearchResult {
    CollegeSearchResult(id: name, name: name, city: "Springfield", state: "OH", website: website)
  }

  func test_search_leavesOutSavedAndListedColleges() async {
    service.savedSchools = [SavedSchool(id: "s1", name: "Demo State", website: nil)]
    service.rows = [.fixture(name: "Demo Tech")]
    colleges.stubbedSearchResults = [college("Demo State"), college("Demo Tech"), college("Demo College")]
    let sut = AddEventSchoolViewModel(list: await loaded(), colleges: colleges)
    sut.query = "Demo"
    await sut.search()
    XCTAssertEqual(sut.savedMatches.map(\.name), ["Demo State"])
    XCTAssertEqual(sut.collegeMatches.map(\.name), ["Demo College"])
    XCTAssertTrue(sut.canAddTyped)
  }

  func test_failedSearch_stillLetsThemAddTheTypedName() async {
    colleges.shouldThrowError = true
    let sut = AddEventSchoolViewModel(list: await loaded(), colleges: colleges)
    sut.query = "Demo State"
    await sut.search()
    XCTAssertTrue(sut.didSearchFail)
    XCTAssertTrue(sut.canAddTyped)
    await sut.addName(sut.typed)
    XCTAssertEqual(sut.list.rows.map(\.name), ["Demo State"])
    XCTAssertEqual(sut.notice, "Demo State added")
    XCTAssertEqual(sut.query, "")
  }

  func test_cancelledSearch_neverSaysItFailed() async {
    colleges.shouldThrowError = true
    let sut = AddEventSchoolViewModel(list: await loaded(), colleges: colleges)
    sut.query = "Demo State"
    let search = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      await sut.search()
    }
    await search.value
    XCTAssertFalse(sut.didSearchFail)
  }

  func test_collegeWithASavedSchoolsWebsite_asksIfItsTheSame() async {
    let saved = SavedSchool(id: "s1", name: "Demo State", website: "https://www.demo.edu/athletics")
    service.savedSchools = [saved]
    let sut = AddEventSchoolViewModel(list: await loaded(), colleges: colleges)
    await sut.choose(college("Demo State University", website: "demo.edu"))
    XCTAssertEqual(sut.sameSchool, .init(saved: saved, college: "Demo State University"))
    XCTAssertEqual(service.writeCount, 0)
    await sut.choose(saved)
    XCTAssertNil(sut.sameSchool)
    XCTAssertEqual(sut.list.rows.map(\.schoolId), ["s1"])
  }
}
