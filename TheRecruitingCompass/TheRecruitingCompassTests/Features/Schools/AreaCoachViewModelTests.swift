import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// The school card and coach page: what they show, the save and clear, and the columns behind them.
@MainActor
final class AreaCoachViewModelTests: XCTestCase {
  nonisolated deinit {}

  private let schools = MockSchoolsService()
  private let coaches = MockCoachesService()
  private let cache = InMemoryCache()
  private var announcements: [String] = []

  private func coach(_ id: String = "c1") -> Coach {
    Coach(id: id, firstName: "Jordan", lastName: "Delgado", email: "j@x.com", phone: nil, position: "Head coach",
          schoolId: "s1", createdAt: "", updatedAt: "")
  }

  private func email(_ direction: Direction, coachId: String = "c1") -> Interaction {
    Interaction(
      id: "\(direction.rawValue)-\(coachId)", type: .email, direction: direction, schoolId: "s1", coachId: coachId,
      subject: nil, content: nil, sentiment: nil, occurredAt: "2999-05-01T17:00:00Z", loggedBy: nil, attachments: nil,
      familyUnitId: "f1", createdAt: "2999-05-01T17:00:00Z", updatedAt: nil)
  }

  private func makeModel(gate: WriteGate? = nil, isContacted: Bool = false) -> AreaCoachViewModel {
    AreaCoachViewModel(
      writeGate: gate ?? WriteGate(), schoolsService: schools, coachesService: coaches,
      contactService: SchoolContactService(hasRow: { _, _ in isContacted }), cache: cache, familyUnitId: { "f1" },
      today: { "2999-06-10" }, announce: { [weak self] in self?.announcements.append($0) })
  }

  // MARK: - Card

  func test_cardState_coversEverySituation() {
    typealias State = AreaCoachViewModel.CardState
    let saved = coach()
    func state(_ id: String?, _ list: [Coach], loading: Bool) -> State {
      AreaCoachViewModel.cardState(areaCoachId: id, coaches: list, isLoading: loading)
    }
    XCTAssertEqual(state(nil, [saved], loading: false), .empty)
    XCTAssertEqual(state(nil, [], loading: true), .empty)
    XCTAssertEqual(state("c1", [saved], loading: false), .saved(saved))
    XCTAssertEqual(state("c1", [saved], loading: true), .saved(saved))
    XCTAssertEqual(state("c1", [], loading: true), .loading)
    XCTAssertEqual(state("c1", [coach("c2")], loading: false), .unavailable)
  }

  func test_cardSaysLoading_whileTheSchoolPageHasNotAskedForCoachesYet() {
    let viewModel = SchoolDetailViewModel(schoolId: "s1", schoolsService: schools, coachesService: coaches)
    XCTAssertFalse(viewModel.isAwaitingCoaches)
    viewModel.isLoading = true
    XCTAssertTrue(viewModel.isAwaitingCoaches)
    viewModel.isLoading = false
    viewModel.isLoadingCoaches = true
    XCTAssertTrue(viewModel.isAwaitingCoaches)
  }

  func test_nextStep_introducesThenFollowsUp_andStaysQuietOtherwise() async {
    let fromStaffPage = SavedAreaCoach(coachId: "c1", source: .staffPage)
    let model = makeModel()
    XCTAssertNil(model.nextStep(for: coach(), saved: fromStaffPage), "contacts not loaded")
    coaches.stubbedSchoolInteractions = [email(.inbound, coachId: "c2")]
    await model.loadContacts(schoolId: "s1")
    XCTAssertEqual(model.nextStep(for: coach(), saved: fromStaffPage)?.action, "Introduce yourself")

    coaches.stubbedSchoolInteractions = [email(.outbound)]
    await model.loadContacts(schoolId: "s1")
    XCTAssertNil(model.nextStep(for: coach(), saved: fromStaffPage))
    XCTAssertEqual(
      model.nextStep(for: coach(), saved: SavedAreaCoach(coachId: "c1", source: .coachReply))?.action,
      "Write a follow-up")

    let replied = SavedAreaCoach(coachId: "c1", source: .coachReply)
    XCTAssertNotNil(model.nextStep(for: coach(), saved: replied), "there is a suggestion to lose")
    coaches.shouldThrowFetchInteractions = true
    await model.loadContacts(schoolId: "s1")
    XCTAssertNil(model.nextStep(for: coach(), saved: replied), "a failed load claims nothing")
  }

  func test_nextStep_readsTheNewestContactFirst() async {
    func dated(_ direction: Direction, _ day: String) -> Interaction {
      Interaction(
        id: day, type: .email, direction: direction, schoolId: "s1", coachId: "c1", subject: nil, content: nil,
        sentiment: nil, occurredAt: "\(day)T17:00:00Z", loggedBy: nil, attachments: nil, familyUnitId: "f1",
        createdAt: "\(day)T17:00:00Z", updatedAt: nil)
    }
    coaches.stubbedSchoolInteractions = [dated(.inbound, "2999-04-01"), dated(.outbound, "2999-05-01")]
    let model = makeModel()
    await model.loadContacts(schoolId: "s1")
    XCTAssertNil(
      model.nextStep(for: coach(), saved: SavedAreaCoach(coachId: "c1", source: .staffPage)),
      "the athlete wrote last")
  }

  // MARK: - Saving

  func test_save_writesTheWholeAnswer_andClearWritesNothing() async {
    schools.stubbedSchool = AreaCoachMessageTests.school(areaCoachId: "c1")
    let model = makeModel()
    let answer = SavedAreaCoach(coachId: "c1", source: .staffPage, confirmedOn: "2027-01-02")
    let saved = await model.save(answer, schoolId: "s1", coachName: "Jordan Delgado")
    let cleared = await model.save(nil, schoolId: "s1", coachName: nil)
    XCTAssertNotNil(saved)
    XCTAssertNotNil(cleared)
    XCTAssertEqual(schools.areaCoachSaves, [answer, nil])
    XCTAssertNil(model.failure)
    XCTAssertFalse(model.isSaving)
  }

  func test_payload_sendsAllThreeColumns_evenWhenBlank() throws {
    func json(_ coach: SavedAreaCoach?) throws -> [String: Any] {
      try XCTUnwrap(JSONSerialization.jsonObject(
        with: JSONEncoder().encode(AreaCoachPayload(coach: coach))) as? [String: Any])
    }
    let keys = ["area_coach_confirmed_on", "area_coach_id", "area_coach_source"]
    let cleared = try json(nil)
    XCTAssertEqual(cleared.keys.sorted(), keys)
    XCTAssertTrue(cleared.values.allSatisfy { $0 is NSNull })
    let bare = try json(SavedAreaCoach(coachId: "c1"))
    XCTAssertEqual(bare.keys.sorted(), keys, "a blank source and date replace the last coach's")
    XCTAssertEqual(bare["area_coach_id"] as? String, "c1")
    XCTAssertTrue(bare["area_coach_source"] is NSNull)
    let full = try json(SavedAreaCoach(coachId: "c1", source: .coachReply, confirmedOn: "2027-01-02"))
    XCTAssertEqual(full["area_coach_source"] as? String, "coach_reply")
    XCTAssertEqual(full["area_coach_confirmed_on"] as? String, "2027-01-02")
  }

  func test_failedSaveAndClear_sayWhatDidNotHappen() async {
    schools.shouldThrowError = true
    let model = makeModel()
    let saved = await model.save(SavedAreaCoach(coachId: "c1"), schoolId: "s1", coachName: "Jordan Delgado")
    XCTAssertNil(saved)
    XCTAssertEqual(model.failure, "Couldn't save this coach. Check your connection and try again.")
    let cleared = await model.save(nil, schoolId: "s1", coachName: nil)
    XCTAssertNil(cleared)
    XCTAssertEqual(model.failure, "Couldn't clear this coach. Try again in a moment.")
  }

  func test_readOnlyPlan_writesNothing_andShowsTheNotice() async {
    let gate = WriteGate()
    gate.isReadOnly = { true }
    let saved = await makeModel(gate: gate).save(SavedAreaCoach(coachId: "c1"), schoolId: "s1", coachName: "Jordan Delgado")
    XCTAssertNil(saved)
    XCTAssertTrue(schools.areaCoachSaves.isEmpty)
    XCTAssertTrue(gate.isShowingNotice)
  }

  func test_secondSaveWhileOneIsInFlight_isIgnored() async {
    schools.stubbedSchool = AreaCoachMessageTests.school(areaCoachId: "c1")
    let gate = AsyncGate()
    schools.areaCoachGate = gate
    let model = makeModel()
    let first = Task { await model.save(SavedAreaCoach(coachId: "c1"), schoolId: "s1", coachName: "Jordan Delgado") }
    while schools.areaCoachSaves.isEmpty { await Task.yield() }
    XCTAssertTrue(model.isSaving)
    let second = Task { await model.save(SavedAreaCoach(coachId: "c2"), schoolId: "s1", coachName: "Jordan Delgado") }
    for _ in 0..<20 { await Task.yield() }
    await gate.open()
    let ignored = await second.value
    _ = await first.value
    XCTAssertNil(ignored)
    XCTAssertEqual(schools.areaCoachSaves.count, 1)
  }

  func test_coachPage_readOnlyPlan_doesNotOpenTheSheet_orClear() {
    let gate = WriteGate()
    gate.isReadOnly = { true }
    let viewModel = CoachDetailViewModel(coachId: "c1", coachesService: coaches)
    viewModel.writeGate.isReadOnly = { true }
    var isMarking = false
    AreaCoachMarking.toggle(
      coach(), school: AreaCoachMessageTests.school(), model: makeModel(gate: gate), viewModel: viewModel,
      isMarking: Binding(get: { isMarking }, set: { isMarking = $0 }))
    XCTAssertFalse(isMarking)
    XCTAssertTrue(viewModel.writeGate.isShowingNotice)
  }

  // MARK: - What no reply can mean

  private static let general = "No reply doesn't always mean no interest. Depending on your sport, grade, and "
    + "division, a coach may not be allowed to answer yet."

  private func rule(
    sport: String = "baseball", gender: String? = nil, url: String? = "https://rules.example/d1",
    verified: String? = "2026-12-01"
  ) -> ContactWindowRule {
    var rule = ContactWindowRule(
      sport: sport, division: "D1", ruleKind: "date_before_grade", reference: "junior", windowDate: "Aug 1",
      notes: nil)
    rule.gender = gender
    rule.sourceUrl = url
    rule.lastVerifiedOn = verified
    return rule
  }

  private func note(
    _ rules: [ContactWindowRule], division: Division? = .d1, sport: String? = "Baseball", gradYear: Int? = 2029
  ) throws -> String {
    PeriodCardContent.noReplyNote(
      rules: rules, division: division, athlete: PeriodAthlete(sport: sport, gender: nil, graduationYear: gradYear),
      now: try XCTUnwrap(DateFormatting.parseDateOnly("2026-12-31")))
  }

  func test_replyNote_givesADateOnlyFromACheckedRule() throws {
    XCTAssertTrue(try note([rule()]).contains("until Aug 1, 2027"))
    XCTAssertEqual(try note([rule(url: nil)]), Self.general)
    XCTAssertEqual(try note([rule(verified: nil)]), Self.general)
  }

  func test_replyNote_staysGeneral_whenADetailIsMissing() throws {
    XCTAssertEqual(try note([rule()], gradYear: nil), Self.general)
    XCTAssertEqual(try note([rule(), rule(sport: "*")], sport: nil), Self.general)
    XCTAssertEqual(try note([rule(sport: "*")], sport: "  "), Self.general)
    XCTAssertEqual(try note([rule()], division: nil), Self.general)
    XCTAssertEqual(try note([rule(gender: "male"), rule(sport: "*")]), Self.general)
  }

  func test_replyNote_dropsTheMayNotBeAllowedLine_onceCoachesCanAnswer() throws {
    let reassurance = "No reply doesn't always mean no interest."
    XCTAssertEqual(try note([rule()], gradYear: 2027), reassurance)
    XCTAssertEqual(try note([], division: .d2), reassurance)
    XCTAssertEqual(try note([], division: .d2, sport: nil), Self.general)
  }

  // MARK: - What VoiceOver hears

  func test_saveAndClear_areAnnounced() async {
    schools.stubbedSchool = AreaCoachMessageTests.school(areaCoachId: "c1")
    let model = makeModel()
    _ = await model.save(SavedAreaCoach(coachId: "c1"), schoolId: "s1", coachName: "Jordan Delgado")
    XCTAssertEqual(announcements, ["Jordan Delgado saved as your area coach"])
    _ = await model.save(nil, schoolId: "s1", coachName: nil)
    XCTAssertEqual(announcements.last, "Area coach cleared")
    XCTAssertEqual(announcements.count, 2)
  }

  func test_failedSaveAndClear_areAnnounced() async {
    schools.shouldThrowError = true
    let model = makeModel()
    _ = await model.save(SavedAreaCoach(coachId: "c1"), schoolId: "s1", coachName: "Jordan Delgado")
    XCTAssertEqual(announcements, ["Couldn't save this coach. Check your connection and try again."])
    _ = await model.save(nil, schoolId: "s1", coachName: nil)
    XCTAssertEqual(announcements.last, "Couldn't clear this coach. Try again in a moment.")
    XCTAssertEqual(announcements.count, 2)
  }

  // MARK: - After a save

  func test_schoolPage_readsTheNewAnswer_afterASave() async {
    schools.stubbedSchool = AreaCoachMessageTests.school()
    let auth = MockAuthManager()
    let page = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: schools, authManager: auth,
      familyManager: ParentViewingAthleteFixture.makeFamilyManager(authManager: auth),
      collegeService: MockCollegeScorecardService(), coachesService: coaches,
      preferenceService: MockPreferenceService(), cache: cache,
      makeContactWindowService: { ContactWindowServiceImpl(fetch: { [] }) })
    await page.loadSchool()
    XCTAssertNil(page.school?.areaCoachId)
    let listKey = ListCacheKeys.schools(familyUnitId: "f1")
    await cache.set([AreaCoachMessageTests.school()], forKey: listKey, ttlSeconds: 60)

    schools.stubbedSchool = AreaCoachMessageTests.school(areaCoachId: "c1")
    _ = await makeModel().save(SavedAreaCoach(coachId: "c1"), schoolId: "s1", coachName: "Jordan Delgado")
    await page.loadSchool()

    XCTAssertEqual(page.school?.areaCoachId, "c1", "the page's cached copy was kept")
    let list = await cache.get([School].self, forKey: listKey)
    XCTAssertNil(list, "the school list's cached copy was kept")
  }

  // MARK: - Contact check

  func test_schoolContactCheck_answersYesNoOrDontKnow() async {
    /// A table that isn't listed can't be read.
    func check(_ answers: [String: Bool]) async -> Bool? {
      await SchoolContactService(hasRow: { table, _ in
        guard let found = answers[table] else { throw URLError(.notConnectedToInternet) }
        return found
      }).isContacted(schoolId: "s1")
    }
    let none = await check(["interactions": false, "athlete_messages": false])
    XCTAssertEqual(none, false)
    let logged = await check(["interactions": true, "athlete_messages": false])
    XCTAssertEqual(logged, true)
    let unlogged = await check(["interactions": false, "athlete_messages": true])
    XCTAssertEqual(unlogged, true)
    let foundDespiteFailure = await check(["athlete_messages": true])
    XCTAssertEqual(foundDespiteFailure, true)
    let unknown = await check(["athlete_messages": false])
    XCTAssertNil(unknown)
  }

  // MARK: - The school row

  private func decode(_ extra: String) throws -> School {
    let json = #"{"id":"s1","user_id":"u1","name":"Lakeshore","status":"interested","family_unit_id":"f1","#
      + #""created_at":"","updated_at":"""# + extra + "}"
    return try JSONDecoder().decode(School.self, from: Data(json.utf8))
  }

  func test_school_loadsWithoutTheColumns_withNulls_andWithAnUnknownSource() throws {
    XCTAssertNil(try decode("").areaCoach)
    XCTAssertNil(
      try decode(#","area_coach_id":null,"area_coach_source":null,"area_coach_confirmed_on":null"#).areaCoach)
    let full = try decode(
      #","area_coach_id":"c1","area_coach_source":"staff_page","area_coach_confirmed_on":"2027-01-02""#)
    XCTAssertEqual(full.areaCoach, SavedAreaCoach(coachId: "c1", source: .staffPage, confirmedOn: "2027-01-02"))
    let later = try decode(#","area_coach_id":"c1","area_coach_source":"something_new""#)
    XCTAssertEqual(later.areaCoach, SavedAreaCoach(coachId: "c1"))
  }

  func test_school_copiesKeepTheAreaCoach() throws {
    let school = try decode(
      #","area_coach_id":"c1","area_coach_source":"other","area_coach_confirmed_on":"2027-01-02""#)
    let copies = [
      school.with(isFavorite: true), school.with(academicInfo: nil), school.with(status: "contacted"),
      school.with(notes: "n"), school.with(pros: []), school.with(cons: []), school.with(website: "w"),
      school.with(questionnaireCompleted: true)
    ]
    for copy in copies {
      XCTAssertEqual(copy.areaCoach, school.areaCoach)
    }
  }

  // MARK: - Staff page link

  func test_staffPageLink_prefersAthletics_andOnlyOpensWebPages() {
    func link(_ athletics: String?, _ website: String?) -> StaffPageLink? {
      let base = AreaCoachMessageTests.school()
      return StaffPageLink(school: School(
        id: base.id, userId: "u1", name: "Lakeshore", location: nil, city: nil, state: nil, division: nil,
        conference: nil, ranking: nil, isFavorite: false, website: website, faviconUrl: nil, twitterHandle: nil,
        instagramHandle: nil, athleticsUrl: athletics, ncaaId: nil, status: "interested", statusChangedAt: nil,
        notes: nil, pros: [], cons: [], offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil,
        coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil, successMetrics: nil,
        familyUnitId: "f1", createdBy: nil, updatedBy: nil, createdAt: "", updatedAt: ""))
    }
    XCTAssertEqual(link("https://go.example.edu", "https://example.edu")?.title, "Lakeshore athletics site")
    XCTAssertEqual(link(nil, "example.edu")?.url.absoluteString, "https://example.edu")
    XCTAssertEqual(link("javascript:alert(1)", "https://example.edu")?.title, "Lakeshore website")
    XCTAssertNil(link("tel:5550100", ""))
    XCTAssertNil(link(nil, nil))
  }
}
