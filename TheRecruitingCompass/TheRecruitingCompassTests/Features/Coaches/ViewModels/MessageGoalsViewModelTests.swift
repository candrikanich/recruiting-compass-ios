import XCTest
@testable import TheRecruitingCompass

/// The goal picker: which goals show, and the message each set of choices writes.
/// Cases match web `MessageGoals.spec.ts`.
@MainActor
final class MessageGoalsViewModelTests: XCTestCase {
  nonisolated deinit {}

  static let today = "2999-06-10"
  var harness: AnalyticsHarness!
  let templates = MockCommunicationTemplatesService()
  let coaches = MockCoachesService()
  let schools = MockSchoolsService()

  override func setUp() {
    super.setUp()
    harness = AnalyticsHarness()
    templates.mockAssembled = [
      "intro": AssembledMessage(
        subject: "{{playerName}}[[referred| · Referred by {{referrerName}}]]",
        body: "[[referred|{{referrerName}} suggested I write. ]]{{programNote}}", requiredVariables: ["programNote"]),
      "update": AssembledMessage(
        subject: "{{playerName}}[[updateTopic| · {{updateTopic}}]]",
        body: "[[openFollowUp|Following up.]]\n\n[[newResults|{{updateHook}}]]\n\n[[newFilm|{{filmLink}} {{filmDescription}}]]",
        requiredVariables: [])
    ]
    templates.mockTemplates = [
      builtIn("event-showcase", "See me at {{eventName}}. {{filmLink}}", required: ["eventName"]),
      builtIn("event-camp-registered", "I registered for {{eventName}}.", required: ["eventName"]),
      builtIn("event-season-schedule", "My schedule."),
      builtIn("post-event-followup", "Thanks for {{eventName}}.", required: ["eventName"]),
      builtIn("thanks-phone-call", "Thanks for the call. {{callNote}}", required: ["callNote"]),
      builtIn("thanks-visit", "Thanks for the visit to {{eventName}}."),
      builtIn("reply-first-response", "Thanks for writing. {{callNote}}"),
      builtIn("update-injury", "I got hurt. {{callNote}}"),
      builtIn("text-update", "Text: {{updateHook}}", type: .message),
      builtIn("text-first", "Hi, it's me.", type: .message),
      builtIn("text-post-call", "Thanks!", type: .message),
      builtIn("text-thanks-visit", "Thanks for {{eventName}}!", type: .message)
    ]
  }

  override func tearDown() {
    harness.restore()
    harness = nil
    super.tearDown()
  }

  func builtIn(
    _ slug: String, _ body: String, type: TemplateType = .email, required: [String] = []) -> CommunicationTemplate {
    CommunicationTemplate(
      id: slug, userId: "", name: slug, type: type, body: body, variables: nil, createdAt: "", updatedAt: "",
      slug: slug, requiredVariables: required, isPredefined: true)
  }

  func ownTemplate(_ type: TemplateType, body: String = "Mine") -> CommunicationTemplate {
    CommunicationTemplate(
      id: "own-\(type.rawValue)", userId: "u1", name: "Mine", type: type, body: body, variables: nil,
      createdAt: "", updatedAt: "")
  }

  func event(
    _ id: String, _ start: String, type: EventType? = .showcase, schoolId: String? = nil, registered: Bool = false
  ) -> EventLite {
    EventLite(
      name: id, startDate: start, endDate: nil, location: nil, city: nil, state: nil, url: nil, id: id,
      type: type, schoolId: schoolId, registered: registered)
  }

  func contact(_ type: InteractionType, _ day: String, _ direction: Direction = .outbound) -> Interaction {
    Interaction(
      id: "\(type.rawValue)-\(day)", type: type, direction: direction, schoolId: "s1", coachId: "c1", subject: nil,
      content: nil, sentiment: nil, occurredAt: "\(day)T17:00:00Z", loggedBy: nil, attachments: nil,
      familyUnitId: "f1", createdAt: "\(day)T17:00:00Z", updatedAt: nil)
  }

  func makeGoals(
    email: String? = "s@x.com", phone: String? = "4405550134", events: [EventLite] = [],
    contacts: [Interaction] = [], isParent: Bool = false,
    messages: any AthleteMessagesServicing = CapturingMessages(),
    guardian: MockGuardianService = MockGuardianService(), registry: GoalStubRegistry = GoalStubRegistry(),
    loaded: Bool = true, event: EventMessage? = nil) async -> MessageGoalsViewModel {
    coaches.stubbedInteractions = contacts
    let composer = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: email, phone: phone,
                   position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: ""),
      schoolName: "Duke University", templatesService: templates,
      templateVariablesService: registry, contextService: GoalStubContext(events: events),
      schoolsService: schools, athleteMessagesService: messages, guardianService: guardian)
    let goals = MessageGoalsViewModel(
      composer: composer, event: event, templatesService: templates, coachesService: coaches,
      today: { Self.today }, contactService: SchoolContactService(hasRow: { _, _ in false }))
    goals.isParent = isParent
    if loaded { await goals.load() }
    return goals
  }

  // MARK: - Which goals

  func test_noContact_suggestsTheIntroFirst_andListsEverything() async {
    let goals = await makeGoals()
    XCTAssertEqual(goals.suggested, .intro)
    XCTAssertEqual(goals.goals, [.intro, .update, .invite, .thanks, .reply])
  }

  func test_newestContactDecides_whateverOrderTheyLoadIn() async {
    let goals = await makeGoals(contacts: [contact(.email, "2999-05-01"), contact(.email, "2999-06-01", .inbound)])
    XCTAssertEqual(goals.goals.first, .reply)
  }

  func test_contactsFailToLoad_suggestsNothing() async {
    coaches.shouldThrowFetchInteractions = true
    let goals = await makeGoals()
    XCTAssertNil(goals.suggested)
    // No area coach message is stubbed, so that goal stays hidden.
    XCTAssertEqual(goals.goals, [.intro, .update, .invite, .thanks, .reply])
    XCTAssertFalse(goals.loadFailed)
  }

  func test_unknownEventType_isIgnored() async {
    let goals = await makeGoals(
      events: [event("Mystery", "2999-06-12", type: nil)], contacts: [contact(.email, "2999-05-01")])
    XCTAssertEqual(goals.suggested, .update)
    XCTAssertTrue(goals.invitable.isEmpty)
  }

  func test_phoneOnly_offersOnlyGoalsWithAText() async {
    let goals = await makeGoals(email: nil)
    XCTAssertEqual(goals.goals, [.update, .thanks])
    XCTAssertNil(goals.suggested)
    goals.begin(.update)
    XCTAssertEqual(goals.composer.channel, .text)
    XCTAssertNil(goals.blocked)
  }

  func test_missingMessages_failTheLoad_andARetryRecovers() async {
    let messages = templates.mockAssembled
    templates.mockAssembled = [:]
    let goals = await makeGoals()
    XCTAssertTrue(goals.loadFailed)
    XCTAssertTrue(harness.transport.events.isEmpty)
    templates.mockAssembled = messages
    await goals.load()
    XCTAssertFalse(goals.loadFailed)
  }

  func test_savedTemplates_areTheFamilysOwn_forAnAvailableChannel() async {
    templates.mockTemplates += [ownTemplate(.email), ownTemplate(.message)]
    let both = await makeGoals()
    XCTAssertEqual(both.savedTemplates.map(\.type), [.email, .message])
    let emailOnly = await makeGoals(phone: nil)
    XCTAssertEqual(emailOnly.savedTemplates.map(\.type), [.email])
  }

  func test_savedTemplates_areHeldBack_whenTheirDetailsCannotBeFilledIn() async {
    templates.mockTemplates.append(ownTemplate(.email, body: "Hi, {{programNote}}"))
    let goals = await makeGoals(registry: GoalStubRegistry(fails: true))
    XCTAssertTrue(goals.loadFailed)
    XCTAssertTrue(goals.savedTemplates.isEmpty, "a coach would get the raw placeholder")
  }

  func test_anInterruptedLoad_startsAgain() async {
    let gate = AsyncGate()
    templates.fetchGate = gate
    let goals = await makeGoals(loaded: false)
    let loading = Task { await goals.load() }
    await Task.yield()
    loading.cancel()
    await gate.open()
    await loading.value
    XCTAssertFalse(goals.isReady)
    XCTAssertTrue(harness.transport.events.isEmpty)

    templates.fetchGate = nil
    await goals.load()
    XCTAssertTrue(goals.isReady)
    XCTAssertFalse(goals.loadFailed)
  }

  func test_reloadingTemplates_showsNewOnes_andKeepsTheOpenMessage() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    templates.mockTemplates.append(ownTemplate(.email))
    await goals.composer.loadTemplates()
    XCTAssertEqual(goals.savedTemplates.map(\.id), ["own-email"])
    XCTAssertEqual(goals.composer.selectedTemplate?.slug, "intro")
  }

  // MARK: - Intro and update

  func test_intro_referralAddsTheirName_andKeepsWhatWasTyped() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Your infield."
    XCTAssertEqual(goals.composer.cleanBody, "Your infield.")
    XCTAssertFalse(goals.composer.isSendBlocked)

    goals.choose { $0.referred = true }
    XCTAssertTrue(goals.composer.isSendBlocked)
    XCTAssertEqual(goals.composer.missingRequiredNames, ["Referrer"])
    goals.composer.authoredValues["referrerName"] = "Marcus Webb"
    XCTAssertEqual(goals.composer.cleanBody, "Marcus Webb suggested I write. Your infield.")
    XCTAssertEqual(goals.composer.cleanSubject, "Pat · Referred by Marcus Webb")
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  func test_intro_seedsTheStarter_butNotForAParent() async {
    let athlete = await makeGoals()
    athlete.begin(.intro)
    XCTAssertEqual(athlete.composer.authoredValues["programNote"],
                   QuickCommunicationViewModel.MissingInfoField.programNoteStarter)
    let parent = await makeGoals(isParent: true)
    parent.begin(.intro)
    XCTAssertNil(parent.composer.authoredValues["programNote"])
    XCTAssertTrue(parent.composer.isSendBlocked)
  }

  func test_intro_usesTheSchoolsSavedReason_andStillShowsIt() async {
    schools.stubbedOutreachNotes = SchoolOutreachNotes(whyProgram: "Saved reason.", fitReason: nil)
    let goals = await makeGoals()
    goals.begin(.intro)
    XCTAssertEqual(goals.composer.cleanBody, "Saved reason.")
    XCTAssertEqual(goals.composer.missingInfoFields.map(\.id), ["programNote"])
  }

  func test_update_needsAnItem_thenAsksOnlyForThoseTicked() async {
    let goals = await makeGoals(contacts: [contact(.email, "2999-05-01")])
    goals.begin(.update)
    XCTAssertEqual(goals.blocked, "Choose at least one thing that's new.")
    goals.choose { $0.items = [.film] }
    XCTAssertNil(goals.blocked)
    // "What's new" and "Why this program?" are usually required, but not by this message.
    XCTAssertEqual(Set(goals.composer.missingRequiredNames), ["Which film?", "Film description"])

    goals.composer.authoredValues["filmLink"] = "https://a.example"
    goals.composer.authoredValues["filmDescription"] = "Reps."
    XCTAssertEqual(goals.composer.cleanBody, "Following up.\n\nhttps://a.example Reps.")
    XCTAssertEqual(goals.composer.cleanSubject, "Pat · New film")
    XCTAssertFalse(goals.composer.isSendBlocked)

    goals.choose { $0.items.insert(.results) }
    XCTAssertEqual(goals.composer.missingRequiredNames, ["Your new results"])
    XCTAssertEqual(goals.composer.authoredValues["filmDescription"], "Reps.")
  }

  func test_injury_isItsOwnMessage_withoutOtherNews() async {
    let goals = await makeGoals()
    goals.begin(.update)
    goals.choose { $0.injury = true }
    XCTAssertNil(goals.blocked)
    XCTAssertEqual(goals.composer.selectedTemplate?.slug, "update-injury")
    XCTAssertFalse(goals.composer.isSendBlocked)
    XCTAssertEqual(goals.channels, [.email])
  }

  func test_updateAsAText_keepsAnswers_andGoesBackToEmail() async {
    let goals = await makeGoals()
    goals.begin(.update)
    goals.choose { $0.items = [.results] }
    goals.composer.authoredValues["updateHook"] = "92 mph."
    goals.setChannel(.text)
    XCTAssertEqual(goals.composer.cleanBody, "Text: 92 mph.")
    goals.choose { $0.firstText = true }
    XCTAssertEqual(goals.composer.selectedTemplate?.slug, "text-first")
    goals.setChannel(.email)
    XCTAssertEqual(goals.composer.cleanBody, "92 mph.")
  }

  // MARK: - Invite

  func test_invite_aSavedEventFillsIn_andADifferentOneDropsItsFilm() async {
    let goals = await makeGoals(events: [event("Summer Classic", "2999-07-01"), event("Fall Classic", "2999-09-01")])
    goals.begin(.invite)
    XCTAssertEqual(goals.blocked, "Choose an event.")
    goals.choose { $0.event = .saved("Summer Classic") }
    goals.composer.authoredValues["filmLink"] = "https://a.example"
    XCTAssertEqual(goals.composer.cleanBody, "See me at Summer Classic. https://a.example")
    goals.choose { $0.event = .saved("Fall Classic") }
    XCTAssertEqual(goals.composer.cleanBody, "See me at Fall Classic.")
  }

  func test_invite_unsavedEvent_isTypedIn() async {
    let goals = await makeGoals()
    goals.begin(.invite)
    goals.choose { $0.event = .unsaved }
    XCTAssertEqual(goals.composer.missingRequiredNames, ["Event name"])
    goals.composer.authoredValues["eventName"] = "Akron Showcase"
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  func test_invite_schedule() async {
    let goals = await makeGoals(events: [event("Summer Classic", "2999-07-01")])
    goals.begin(.invite)
    goals.choose { $0.event = .schedule }
    XCTAssertEqual(goals.composer.cleanBody, "My schedule.")
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  func test_invite_ownCampWithoutRegistration_asksFirst() async {
    let goals = await makeGoals(events: [
      event("Elite Camp", "2999-07-01", type: .camp, schoolId: "s1"), event("Summer Classic", "2999-07-02")])
    goals.begin(.invite)
    goals.choose { $0.event = .saved("Elite Camp") }
    XCTAssertTrue(goals.asksRegistration)
    XCTAssertEqual(goals.blocked, "Say whether you've registered for this camp.")
    goals.choose { $0.registered = false }
    XCTAssertEqual(
      goals.blocked, "Register for the camp first. This message tells the coach you're coming.")
    goals.choose { $0.registered = true }
    XCTAssertNil(goals.blocked)
    XCTAssertEqual(goals.composer.cleanBody, "I registered for Elite Camp.")
    goals.choose { $0.event = .saved("Summer Classic") }
    XCTAssertNil(goals.choices.registered, "a different event starts without an answer")
  }

  func test_invite_registeredOwnCamp_doesNotAsk() async {
    let goals = await makeGoals(
      events: [event("Elite Camp", "2999-07-01", type: .camp, schoolId: "s1", registered: true)])
    goals.begin(.invite)
    goals.choose { $0.event = .saved("Elite Camp") }
    XCTAssertFalse(goals.asksRegistration)
    XCTAssertEqual(goals.composer.selectedTemplate?.slug, "event-camp-registered")
  }

  func test_invite_ownCamp_usesTheSchoolsSavedReason_notTheStarter() async {
    schools.stubbedOutreachNotes = SchoolOutreachNotes(whyProgram: "Saved reason.", fitReason: nil)
    templates.mockTemplates.removeAll { $0.slug == "event-camp-registered" }
    templates.mockTemplates.append(builtIn("event-camp-registered", "{{programNote}}", required: ["programNote"]))
    let goals = await makeGoals(
      events: [event("Elite Camp", "2999-07-01", type: .camp, schoolId: "s1", registered: true)])
    goals.begin(.invite)
    goals.choose { $0.event = .saved("Elite Camp") }
    XCTAssertEqual(goals.composer.cleanBody, "Saved reason.")
    await goals.composer.persistOutreachNotes()
    XCTAssertNil(schools.lastSavedOutreachChanges)

    goals.composer.authoredValues["programNote"] = ""
    goals.setChannel(.text)
    goals.setChannel(.email)
    XCTAssertEqual(goals.composer.authoredValues["programNote"], "", "cleared on purpose stays cleared")
  }

  // MARK: - Thanks and replies

  func test_thanks_preselectsALoggedCallOrCampusVisit_notAnInPersonOne() async {
    let expected: [(InteractionType, ThanksFor?)] = [
      (.phoneCall, .call), (.virtualMeeting, .call), (.officialVisit, .visit), (.unofficialVisit, .visit),
      (.inPersonVisit, nil)]
    for (type, thanks) in expected {
      let goals = await makeGoals(contacts: [contact(type, "2999-06-09")])
      XCTAssertEqual(goals.suggested, .thanks, type.rawValue)
      goals.begin(.thanks)
      XCTAssertEqual(goals.choices.thanks, thanks, type.rawValue)
    }
  }

  func test_thanks_anOldCallIsNotPreselected() async {
    let goals = await makeGoals(contacts: [contact(.phoneCall, "2999-05-01")])
    goals.begin(.thanks)
    XCTAssertNil(goals.choices.thanks)
    XCTAssertEqual(goals.blocked, "Choose what just happened.")
  }

  func test_thanks_aDifferentOneStartsFresh() async {
    let goals = await makeGoals()
    goals.begin(.thanks)
    goals.choose { $0.thanks = .call }
    goals.composer.authoredValues["callNote"] = "The lifting plan."
    goals.choose { $0.thanks = .event }
    XCTAssertNil(goals.composer.authoredValues["callNote"])
  }

  func test_thanks_switchingToTextAndBack_keepsThePickedEvent() async {
    let goals = await makeGoals(events: [event("Junior Day", "2020-07-01", type: .unofficialVisit)])
    goals.begin(.thanks)
    goals.choose { $0.thanks = .visit }
    goals.composer.selectEvent("Junior Day")
    goals.setChannel(.text)
    XCTAssertEqual(goals.composer.cleanBody, "Thanks for Junior Day!")
    goals.setChannel(.email)
    XCTAssertEqual(goals.composer.cleanBody, "Thanks for the visit to Junior Day.")
  }

  func test_thanks_phoneOnly_saysWhenThereIsNoText() async {
    let goals = await makeGoals(email: nil)
    goals.begin(.thanks)
    goals.choose { $0.thanks = .event }
    XCTAssertEqual(goals.blocked, "Add an email for Sam to send this one.")
    goals.choose { $0.thanks = .call }
    XCTAssertNil(goals.blocked)
    XCTAssertEqual(goals.composer.cleanBody, "Thanks!")
  }

  func test_reply_waitsForAChoice_andReportsAMissingTemplate() async {
    let goals = await makeGoals()
    goals.begin(.reply)
    XCTAssertEqual(goals.blocked, "Choose what you want to do.")
    goals.choose { $0.reply = .answer }
    XCTAssertNil(goals.blocked)
    goals.choose { $0.reply = .decline }
    XCTAssertEqual(goals.blocked, "Couldn't load this message. Close it and try again.")
  }

  // MARK: - Write my own, and edits

  func test_own_startsClean_andKeepsItsSubjectAcrossChannels() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.editedBody = "Old"
    goals.composer.sendWarning = "Old warning"
    goals.beginOwn()
    XCTAssertNil(goals.composer.selectedTemplate)
    XCTAssertNil(goals.composer.sendWarning)
    XCTAssertEqual(goals.composer.editableBody, "")
    XCTAssertEqual(goals.channels, [.email, .text])

    goals.composer.editedSubject = "Hello"
    goals.composer.editedBody = "My words"
    goals.setChannel(.text)
    goals.setChannel(.email)
    XCTAssertEqual(goals.composer.cleanSubject, "Hello")
    XCTAssertEqual(goals.composer.messageBody, "My words")
  }

  func test_changingAChoice_startsAnEditedMessageOver() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.editedSubject = "Only the subject"
    XCTAssertTrue(goals.composer.isEdited)
    goals.choose { $0.referred = true }
    XCTAssertFalse(goals.composer.isEdited)
  }

  func test_aFamilysOwnTemplate_stillNeedsTheUsualDetails() async {
    let goals = await makeGoals()
    goals.beginSaved(ownTemplate(.email, body: "New: {{updateHook}}"))
    XCTAssertTrue(goals.composer.isSendBlocked)
  }

  func test_aReasonEditedOut_isNotCheckedLoggedOrSaved() async {
    let messages = CapturingMessages()
    let goals = await makeGoals(messages: messages)
    goals.composer.configureContext(
      loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "tok" })
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Your  infield."

    goals.composer.editedBody = "Hi there.\nYour infield. Thanks!"
    _ = await goals.composer.evaluateGuardrails(.email)
    await goals.composer.logMessageSend(.email)
    XCTAssertEqual(messages.checkedNote, "Your  infield.")
    XCTAssertEqual(messages.loggedNote, "Your  infield.")

    goals.composer.editedBody = "Something else entirely."
    _ = await goals.composer.evaluateGuardrails(.email)
    await goals.composer.logMessageSend(.email)
    await goals.composer.persistOutreachNotes()
    XCTAssertNil(messages.checkedNote)
    XCTAssertNil(messages.loggedNote)
    XCTAssertNil(schools.lastSavedOutreachChanges)
  }

  // MARK: - Analytics

  func test_analytics_sayWhichGoal_neverWhoOrWhat() async {
    let goals = await makeGoals()
    goals.begin(.update)
    goals.choose { $0.items = [.film, .results] }
    goals.composer.authoredValues["updateHook"] = "Secret"
    goals.handedOff()
    let events = harness.transport.events
    XCTAssertEqual(events.map(\.name), ["message_goals_opened", "message_goal_picked", "message_opened"])
    XCTAssertEqual(events[0].properties["suggested"] as? String, "intro")
    XCTAssertEqual(events[1].properties["goal"] as? String, "update")
    XCTAssertEqual(events[1].properties["suggested"] as? Bool, false)
    XCTAssertEqual(events[2].properties["variant"] as? String, "update")
    XCTAssertEqual(events[2].properties["channel"] as? String, "email")
    XCTAssertEqual(events[2].properties["add_ons"] as? [String], ["results", "film"])
    XCTAssertEqual(Set(events[2].properties.keys), ["goal", "channel", "variant", "add_ons", "platform"])
  }
}

final class CapturingMessages: AthleteMessagesServicing, @unchecked Sendable {
  private(set) var checkedNote: String?
  private(set) var loggedNote: String?

  func checkSend(_ input: SendCheckInput, accessToken: String?) async throws -> SendCheckResult {
    checkedNote = input.programNote
    return SendCheckResult(
      programNoteReused: false, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)
  }

  func logSend(_ input: LogMessageInput, accessToken: String?) async throws { loggedNote = input.programNote }
}

struct GoalStubRegistry: TemplateVariablesServicing {
  var fails = false

  func fetchRegistry() async throws -> [TemplateVariableDef] {
    if fails { throw URLError(.notConnectedToInternet) }
    func authored(_ key: String, _ label: String, usuallyRequired: Bool = false) -> TemplateVariableDef {
      TemplateVariableDef(
        key: key, label: label, category: "authored", sourceType: .authored, isRequiredDefault: usuallyRequired)
    }
    return [
      TemplateVariableDef(key: "playerName", label: "Name", category: "player", sourceType: .column,
                          sourcePath: "column:users.full_name"),
      TemplateVariableDef(key: "eventName", label: "Event name", category: "event", sourceType: .column,
                          sourcePath: "column:events.name"),
      authored("programNote", "Program note", usuallyRequired: true),
      authored("updateHook", "What's new", usuallyRequired: true),
      TemplateVariableDef(key: "eventDates", label: "Event dates", category: "event", sourceType: .computed),
      authored("rosterNeedNote", "Their roster need"),
      authored("referrerName", "Referrer"), authored("filmLink", "Which film?"),
      authored("filmDescription", "Film description"), authored("callNote", "Something specific")
    ]
  }
}

struct GoalStubContext: TemplateContextProviding {
  let events: [EventLite]
  var derived: [String: String] = [:]
  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    ResolverContext(
      tables: ["users": ["full_name": "Pat", "graduation_year": "3001"], "schools": ["division": "D2"]],
      prefs: [:], authored: authored, derived: derived, metrics: [], events: events, now: now)
  }
}
