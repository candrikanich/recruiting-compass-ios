import XCTest
@testable import TheRecruitingCompass

/// "Find my area coach" in the message sheet: when it's offered, what it writes, the hometown, and the
/// notes on a first email. Made-up athlete, coach and school.
@MainActor
final class AreaCoachMessageTests: XCTestCase {
  nonisolated deinit {}

  private static let today = "2999-06-10"
  private static let note = "I watched your regional final."
  var harness: AnalyticsHarness!
  let templates = MockCommunicationTemplatesService()
  let coaches = MockCoachesService()
  let schools = MockSchoolsService()
  let preferences = MockPreferenceService()
  let films = AreaFilmStub()

  override func setUp() {
    super.setUp()
    harness = AnalyticsHarness()
    let areaCoach = AssembledMessage(
      subject: "[[gradYear|{{gradYear}} ]]recruit[[hometownCity| from {{hometownCity}}]]: quick question",
      body: "{{programNote}}\n\n[[askArea|Who on your staff recruits {{hometownCity}}, {{hometownState}}?]]"
        + "[[askStaff|Who on your staff is the best contact?]]\n\n{{playerName}}\n\n[[showVideo|Film: {{filmLink}}]]",
      requiredVariables: ["programNote"])
    templates.mockAssembled = [
      "intro": AssembledMessage(
        subject: "{{playerName}}", body: "{{programNote}}\n\nMy name is {{playerName}}.",
        requiredVariables: ["programNote"]),
      "roster-need": AssembledMessage(subject: "{{playerName}}", body: "{{rosterNeedNote}}", requiredVariables: []),
      "intro-dm": AssembledMessage(subject: "", body: "Hi from {{playerName}}.", requiredVariables: []),
      "update": AssembledMessage(subject: "{{playerName}}", body: "News.", requiredVariables: []),
      "area-coach": areaCoach
    ]
    templates.mockTemplates = [CommunicationTemplate(
      id: "event-showcase", userId: "", name: "Showcase", type: .email, body: "See me.", variables: nil,
      createdAt: "", updatedAt: "", slug: "event-showcase", requiredVariables: [], isPredefined: true)]
    schools.stubbedSchool = Self.school()
  }

  override func tearDown() {
    harness.restore()
    harness = nil
    super.tearDown()
  }

  static func school(areaCoachId: String? = nil, source: String? = nil, division: String? = "D1") -> School {
    School(
      id: "s1", userId: "u1", name: "Lakeshore University", location: nil, city: nil, state: nil,
      division: division, conference: nil, ranking: nil, isFavorite: false, website: nil, faviconUrl: nil,
      twitterHandle: nil, instagramHandle: nil, ncaaId: nil, status: "interested", statusChangedAt: nil, notes: nil,
      pros: [], cons: [], offerDetails: nil, academicInfo: nil, amenities: nil, coachingPhilosophy: nil,
      coachingStyle: nil, recruitingApproach: nil, communicationStyle: nil, successMetrics: nil, familyUnitId: "f1",
      createdBy: nil, updatedBy: nil, createdAt: "", updatedAt: "", areaCoachId: areaCoachId, areaCoachSource: source)
  }

  private func email(_ day: String, _ direction: Direction = .outbound) -> Interaction {
    Interaction(
      id: "\(day)-\(direction.rawValue)", type: .email, direction: direction, schoolId: "s1", coachId: "c1",
      subject: nil, content: nil, sentiment: nil, occurredAt: "\(day)T17:00:00Z", loggedBy: nil, attachments: nil,
      familyUnitId: "f1", createdAt: "\(day)T17:00:00Z", updatedAt: nil)
  }

  func makeGoals(
    contacts: [Interaction] = [], isSchoolContacted: Bool? = false, coachEmail: String? = "s@x.com",
    isParent: Bool = false, athleteUserId: String = "a1", loggedBy: String = "a1", familyUnitId: String? = "f1",
    messages: any AthleteMessagesServicing = CapturingMessages(), rules: [ContactWindowRule] = [],
    now: Date = Date(), gender: String? = nil) async -> MessageGoalsViewModel {
    coaches.stubbedInteractions = contacts
    let composer = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Jordan", lastName: "Delgado", email: coachEmail, phone: nil,
                   position: "Head coach", schoolId: "s1", instagramHandle: "coachj", createdAt: "", updatedAt: ""),
      schoolName: "Lakeshore University", templatesService: templates, videoLinksService: films,
      templateVariablesService: AreaRegistry(), contextService: AreaContext(preferences: preferences, gender: gender),
      schoolsService: schools, contactWindowService: ContactWindowServiceImpl(fetch: { rules }),
      athleteMessagesService: messages, guardianService: MockGuardianService(), preferenceService: preferences)
    composer.isParent = isParent
    composer.configureContext(
      loggedBy: loggedBy, familyUnitId: familyUnitId, athleteUserId: athleteUserId, accessToken: { "tok" })
    let goals = MessageGoalsViewModel(
      composer: composer, templatesService: templates, coachesService: coaches, today: { Self.today },
      contactService: SchoolContactService(hasRow: { _, _ in
        guard let isSchoolContacted else { throw URLError(.notConnectedToInternet) }
        return isSchoolContacted
      }),
      now: { now })
    goals.isParent = isParent
    await goals.load()
    return goals
  }

  // MARK: - The goal

  func test_firstContactAtASchool_suggestsFindingTheAreaCoach() async {
    let goals = await makeGoals()
    XCTAssertEqual(goals.suggested, .areaCoach)
    XCTAssertEqual(goals.goals.prefix(2), [.areaCoach, .intro])
  }

  func test_goalStaysHidden_untilItsMessageLoads() async {
    templates.mockAssembled["area-coach"] = nil
    let goals = await makeGoals()
    XCTAssertFalse(goals.goals.contains(.areaCoach))
    XCTAssertEqual(goals.suggested, .intro)
    XCTAssertFalse(goals.loadFailed)
  }

  func test_goalIsNotSuggested_whenContactedUnknownOrAnswered() async {
    let contacted = await makeGoals(isSchoolContacted: true)
    XCTAssertEqual(contacted.suggested, .intro)
    let unknown = await makeGoals(isSchoolContacted: nil)
    XCTAssertEqual(unknown.suggested, .intro)
    let noSchool = await makeGoals(familyUnitId: nil)
    XCTAssertEqual(noSchool.suggested, .intro, "a saved coach can't be ruled out without the school")
    schools.stubbedSchool = Self.school(areaCoachId: "c2")
    let saved = await makeGoals()
    XCTAssertEqual(saved.suggested, .intro)
    XCTAssertTrue(saved.goals.contains(.areaCoach), "still listed")
  }

  func test_coachWhoSaidItsThem_getsAFollowUp() async {
    schools.stubbedSchool = Self.school(areaCoachId: "c1", source: "coach_reply")
    let goals = await makeGoals(contacts: [email("2999-05-01")], isSchoolContacted: true)
    XCTAssertEqual(goals.suggested, .reply)
  }

  func test_withoutAnEmailAddress_theGoalIsNotOffered() async {
    let goals = await makeGoals(coachEmail: nil)
    XCTAssertFalse(goals.goals.contains(.areaCoach))
  }

  // MARK: - The message

  func test_programNoteStartsBlank_andHoldsTheSend() async {
    schools.stubbedOutreachNotes = SchoolOutreachNotes(
      whyProgram: QuickCommunicationViewModel.MissingInfoField.programNoteStarter, fitReason: nil)
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    XCTAssertEqual(goals.composer.authoredValues["programNote"], "")
    XCTAssertTrue(goals.composer.isSendBlocked)
    let row = goals.composer.missingInfoFields.first { $0.id == "programNote" }
    XCTAssertEqual(row?.title, "One true sentence about this program")
    XCTAssertNil(row?.prefill)
    XCTAssertNil(row?.flag)
    XCTAssertEqual(row?.editableByParent, false)
  }

  func test_savedReason_isUsed_andTheIntroKeepsItsStarter() async {
    schools.stubbedOutreachNotes = SchoolOutreachNotes(whyProgram: "Your infield.", fitReason: nil)
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    XCTAssertEqual(goals.composer.authoredValues["programNote"], "Your infield.")

    schools.stubbedOutreachNotes = SchoolOutreachNotes(whyProgram: nil, fitReason: nil)
    let fresh = await makeGoals()
    fresh.begin(.intro)
    XCTAssertEqual(
      fresh.composer.authoredValues["programNote"], QuickCommunicationViewModel.MissingInfoField.programNoteStarter)
    XCTAssertFalse(fresh.composer.asksAreaCoach)
  }

  func test_editedMessage_mustSaySomethingBeforeItsQuestion() async {
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    goals.composer.editedBody = "Who on your staff recruits Akron, OH?"
    XCTAssertTrue(goals.composer.isSendBlocked)
    XCTAssertEqual(
      goals.composer.preSendIssues.first { $0.kind == "noteBeforeQuestion" }?.message,
      "Add a sentence about this program before your question to send this message.")

    goals.composer.editedBody = "I saw your win. Who on your staff recruits Akron, OH?"
    XCTAssertFalse(goals.composer.preSendIssues.contains { $0.kind == "noteBeforeQuestion" })
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  func test_filmLink_isOffUntilAskedFor() async {
    films.links = [AreaFilmStub.link("https://hudl.example/v/2")]
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    goals.composer.authoredValues["programNote"] = Self.note
    XCTAssertFalse(goals.composer.cleanBody.contains("Film:"))
    goals.choose { $0.includeVideo = true }
    XCTAssertTrue(goals.composer.cleanBody.contains("Film: https://hudl.example/v/2"))
    XCTAssertTrue(goals.composer.cleanBody.contains(Self.note), "what was typed stays")
    goals.choose { $0.question = .staff }
    XCTAssertTrue(goals.composer.cleanBody.contains("best contact?"))
  }

  // MARK: - Hometown

  func beginAreaCoach(_ goals: MessageGoalsViewModel, city: String = "Akron", state: String = "OH") {
    goals.begin(.areaCoach)
    goals.composer.authoredValues["programNote"] = Self.note
    goals.composer.authoredValues["hometownCity"] = city
    goals.composer.authoredValues["hometownState"] = state
  }

  func test_savedHometown_isUsed_andNotAskedFor() async {
    preferences.stubbedHomeLocation = HomeLocation(city: "Toledo", state: "OH")
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    XCTAssertTrue(goals.composer.cleanBody.contains("recruits Toledo, OH?"))
    XCTAssertFalse(goals.composer.missingInfoFields.contains { $0.id.hasPrefix("hometown") })
    XCTAssertFalse(goals.composer.offersHometownSave)
    goals.composer.authoredValues["hometownCity"] = "Elsewhere"
    XCTAssertTrue(goals.composer.cleanBody.contains("recruits Toledo, OH?"), "the saved one wins")
  }

  func test_noSavedHometown_isTyped_andFillsTheMessage() async {
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    let rows = goals.composer.missingInfoFields.filter { $0.id.hasPrefix("hometown") }
    XCTAssertEqual(rows.map(\.id), ["hometownCity", "hometownState"])
    XCTAssertEqual(rows.map(\.isRequired), [true, true])
    XCTAssertFalse(goals.composer.savesHometown, "off by default")
    beginAreaCoach(goals)
    XCTAssertTrue(goals.composer.cleanBody.contains("recruits Akron, OH?"))
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  func test_smallStaffQuestion_doesNotAskForAHometown() async {
    let goals = await makeGoals()
    goals.begin(.areaCoach)
    goals.choose { $0.question = .staff }
    XCTAssertFalse(goals.composer.missingInfoFields.contains { $0.id.hasPrefix("hometown") })
    XCTAssertFalse(goals.composer.offersHometownSave)
  }

  func test_hometownSave_isOfferedToTheAthleteOnly() async {
    let athlete = await makeGoals()
    beginAreaCoach(athlete)
    XCTAssertTrue(athlete.composer.offersHometownSave)

    let parent = await makeGoals(isParent: true)
    beginAreaCoach(parent)
    XCTAssertFalse(parent.composer.offersHometownSave)

    let someoneElse = await makeGoals(athleteUserId: "a1", loggedBy: "p1")
    beginAreaCoach(someoneElse)
    XCTAssertFalse(someoneElse.composer.offersHometownSave)

    let readOnly = await makeGoals()
    beginAreaCoach(readOnly)
    readOnly.composer.writeGate.isReadOnly = { true }
    XCTAssertFalse(readOnly.composer.offersHometownSave)
  }

  func test_instagramIntroThatMentionsAHometown_offersNoSave() async {
    templates.mockAssembled["intro-dm"] = AssembledMessage(
      subject: "", body: "Hi, I'm {{playerName}} from {{hometownCity}}.", requiredVariables: [])
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.setChannel(.dm)
    XCTAssertTrue(
      goals.composer.missingInfoFields.contains { $0.id == "hometownCity" }, "the message does mention it")
    XCTAssertFalse(goals.composer.offersHometownSave)
  }

  func test_tickedHometown_isWrittenOverTheRestOfTheAddress() async {
    preferences.stubbedHomeLocation = HomeLocation(address: "1 Made Up Lane", zip: "00000", latitude: 1, longitude: 2)
    let goals = await makeGoals()
    beginAreaCoach(goals)
    goals.composer.savesHometown = true
    await goals.composer.commitMissingInfo()
    XCTAssertEqual(
      preferences.savedHomeLocation,
      HomeLocation(address: "1 Made Up Lane", city: "Akron", state: "OH", zip: "00000", latitude: 1, longitude: 2))
    XCTAssertEqual(preferences.savedUserIds, ["a1"])
    XCTAssertNil(goals.composer.hometownNotice)
    // The mock never hands the save back, so the typed one still has to fill the message.
    XCTAssertTrue(goals.composer.cleanBody.contains("recruits Akron, OH?"))
  }

  func test_savedAndReadBack_theSavedHometownTakesOver() async {
    let goals = await makeGoals()
    beginAreaCoach(goals)
    goals.composer.savesHometown = true
    preferences.onSave = { [preferences] _ in preferences.stubbedHomeLocation = HomeLocation(city: "Akron", state: "OH") }
    await goals.composer.commitMissingInfo()
    XCTAssertNil(goals.composer.authoredValues["hometownCity"])
    XCTAssertNil(goals.composer.authoredValues["hometownState"])
    XCTAssertTrue(goals.composer.cleanBody.contains("recruits Akron, OH?"))
    XCTAssertFalse(goals.composer.missingInfoFields.contains { $0.id.hasPrefix("hometown") })
  }

  func test_untickedHometown_isNotWritten() async {
    let goals = await makeGoals()
    beginAreaCoach(goals)
    await goals.composer.commitMissingInfo()
    XCTAssertEqual(preferences.saveCallCount, 0)
  }

  func test_savedLocationThatCannotLoad_isNeverWritten() async {
    let goals = await makeGoals()
    beginAreaCoach(goals)
    goals.composer.savesHometown = true
    preferences.errorsByCategory[.location] = URLError(.notConnectedToInternet)
    await goals.composer.commitMissingInfo()
    XCTAssertEqual(preferences.saveCallCount, 0)
    XCTAssertNotNil(goals.composer.hometownNotice)
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  func test_failedHometownSave_isSaidOnce_andDoesNotHoldTheMessage() async {
    preferences.saveErrorsByCategory[.location] = URLError(.notConnectedToInternet)
    let goals = await makeGoals()
    beginAreaCoach(goals)
    goals.composer.savesHometown = true
    await goals.composer.commitMissingInfo()
    XCTAssertEqual(
      goals.composer.hometownNotice, "Couldn't save your hometown. You can still use it in this message.")
    XCTAssertFalse(goals.composer.isSendBlocked)
    XCTAssertTrue(goals.composer.cleanBody.contains("recruits Akron, OH?"))
    XCTAssertFalse(goals.composer.savesHometown)
    await goals.composer.commitMissingInfo()
    XCTAssertNil(goals.composer.hometownNotice)
  }

  // MARK: - The warning about messaging the program again

  private func sendsWithoutWarning(
    _ goals: MessageGoalsViewModel, configure: (MessageGoalsViewModel) -> Void = { _ in }) async -> Bool {
    goals.begin(.intro)
    configure(goals)
    goals.composer.authoredValues["programNote"] = Self.note
    return await goals.composer.evaluateGuardrails(.email)
  }

  func test_firstIntroToTheSavedAreaCoach_isNotHeldAsARepeat() async {
    schools.stubbedSchool = Self.school(areaCoachId: "c1")
    let intro = await makeGoals(messages: RecentMessages())
    let introSent = await sendsWithoutWarning(intro)
    XCTAssertTrue(introSent)
    let rosterNeed = await makeGoals(messages: RecentMessages())
    let rosterSent = await sendsWithoutWarning(rosterNeed) { $0.choose { $0.rosterNeed = true } }
    XCTAssertEqual(rosterNeed.composer.selectedTemplate?.slug, "roster-need")
    XCTAssertTrue(rosterSent)
  }

  func test_otherMessages_keepTheRepeatWarning() async {
    schools.stubbedSchool = Self.school(areaCoachId: "c2")
    let otherCoach = await makeGoals(messages: RecentMessages())
    let otherSent = await sendsWithoutWarning(otherCoach)
    XCTAssertFalse(otherSent)

    schools.stubbedSchool = Self.school(areaCoachId: "c1")
    let later = await makeGoals(contacts: [email("2999-05-01")], messages: RecentMessages())
    let laterSent = await sendsWithoutWarning(later)
    XCTAssertFalse(laterSent, "not the first intro")

    coaches.shouldThrowFetchInteractions = true
    let unknown = await makeGoals(messages: RecentMessages())
    let unknownSent = await sendsWithoutWarning(unknown)
    XCTAssertFalse(unknownSent, "past contacts unknown")
    coaches.shouldThrowFetchInteractions = false

    let question = await makeGoals(messages: RecentMessages())
    beginAreaCoach(question)
    let questionSent = await question.composer.evaluateGuardrails(.email)
    XCTAssertFalse(questionSent, "only the intro")
  }

  // MARK: - Notes on a first email

  func test_isFirstEmail_byHowTheMessageStarted() async {
    let goals = await makeGoals()
    XCTAssertFalse(goals.isFirstEmail, "nothing open")
    goals.begin(.intro)
    XCTAssertTrue(goals.isFirstEmail)
    goals.setChannel(.dm)
    XCTAssertFalse(goals.isFirstEmail, "a direct message")
    goals.begin(.areaCoach)
    XCTAssertTrue(goals.isFirstEmail)
    goals.begin(.update)
    XCTAssertFalse(goals.isFirstEmail)
    goals.beginOwn()
    XCTAssertTrue(goals.isFirstEmail)

    let written = await makeGoals(contacts: [email("2999-05-01")])
    written.beginOwn()
    XCTAssertFalse(written.isFirstEmail)
    coaches.shouldThrowFetchInteractions = true
    let unknown = await makeGoals()
    unknown.beginOwn()
    XCTAssertFalse(unknown.isFirstEmail)
  }

  func test_openingTip_showsForAFirstEmailThatOpensWithTheAthlete_andStaysDismissed() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    XCTAssertFalse(goals.showsOpeningTip, "it opens with the program")
    goals.composer.editedBody = "My name is Sam Rivera."
    XCTAssertTrue(goals.showsOpeningTip)
    XCTAssertFalse(goals.composer.isSendBlocked && goals.composer.preSendIssues.isEmpty)
    goals.isTipDismissed = true
    XCTAssertFalse(goals.showsOpeningTip)
    goals.begin(.intro)
    goals.composer.editedBody = "My name is Sam Rivera."
    XCTAssertTrue(goals.showsOpeningTip, "the next message starts over")
  }

  func test_replyNote_usesTheAthletesCheckedRule() async throws {
    let now = try XCTUnwrap(DateFormatting.parseDateOnly("2026-12-31"))
    var rule = ContactWindowRule(
      sport: "baseball", division: "D1", ruleKind: "date_before_grade", reference: "junior", windowDate: "Aug 1",
      notes: nil)
    rule.sourceUrl = "https://rules.example/d1"
    rule.lastVerifiedOn = "2026-12-01"
    let goals = await makeGoals(rules: [rule], now: now)
    XCTAssertEqual(
      goals.replyNote,
      "No reply doesn't always mean no interest. For your grade and sport, coaches can't call or message you "
        + "until Aug 1, 2027. You can write to them first. Rules change. Confirm with the NCAA or the school.")
  }
}

final class RecentMessages: AthleteMessagesServicing, @unchecked Sendable {
  func checkSend(_ input: SendCheckInput, accessToken: String?) async throws -> SendCheckResult {
    SendCheckResult(programNoteReused: false, daysSinceLastContact: 1, recentContact: true, messageCountToSchool: 3)
  }
  func logSend(_ input: LogMessageInput, accessToken: String?) async throws {}
}

final class AreaFilmStub: VideoLinksManaging, @unchecked Sendable {
  var links: [VideoLink] = []

  static func link(_ url: String, health: VideoLinkHealth = .healthy) -> VideoLink {
    VideoLink(
      id: url, userId: "a1", familyUnitId: "f1", platform: .hudl, url: url, title: "Film", position: 0,
      healthStatus: health, lastHealthCheck: nil, createdAt: nil, updatedAt: nil)
  }

  func fetchVideoLinks(userId: String) async throws -> [VideoLink] { links }
  func hasVideoLink(userId: String) async throws -> Bool { !links.isEmpty }
  func createVideoLink(_ request: VideoLinkCreateRequest) async throws -> VideoLink { throw URLError(.badURL) }
  func updateVideoLink(id: String, userId: String, _ request: VideoLinkUpdateRequest) async throws -> VideoLink {
    throw URLError(.badURL)
  }
  func deleteVideoLink(id: String, userId: String) async throws {}
}

private struct AreaRegistry: TemplateVariablesServicing {
  func fetchRegistry() async throws -> [TemplateVariableDef] {
    func authored(_ key: String, _ label: String) -> TemplateVariableDef {
      TemplateVariableDef(key: key, label: label, category: "authored", sourceType: .authored)
    }
    func column(_ key: String, _ label: String, _ path: String) -> TemplateVariableDef {
      TemplateVariableDef(key: key, label: label, category: "player", sourceType: .column, sourcePath: path)
    }
    return [
      column("playerName", "Name", "column:users.full_name"),
      column("gradYear", "Class year", "column:users.graduation_year"),
      column("hometownCity", "Hometown city", "pref:location.city"),
      column("hometownState", "Hometown state", "pref:location.state"),
      authored("programNote", "Program note"), authored("rosterNeedNote", "Their roster need"),
      authored("filmLink", "Which film?")
    ]
  }
}

/// Reads the home location the way the real context does, so a save shows up on the next read.
private struct AreaContext: TemplateContextProviding {
  let preferences: MockPreferenceService
  var gender: String?

  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    let location: HomeLocation? = try? await preferences.fetchPreferences(category: .location, userId: athleteUserId)
    let saved = ["city": location?.city, "state": location?.state].compactMapValues { $0 }
    return ResolverContext(
      tables: ["users": ["full_name": "Sam Rivera", "graduation_year": "2029"],
               "schools": ["division": school?.division ?? ""]],
      prefs: gender.map { ["gender": $0] } ?? [:], locationPrefs: saved, authored: authored,
      derived: ["sport": "Baseball"], metrics: [], events: [], now: now)
  }
}
