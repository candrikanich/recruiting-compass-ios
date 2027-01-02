import XCTest
@testable import TheRecruitingCompass

/// A message opened from an event: the event is set, the wording fits who's being written to, and the send is logged to it.
@MainActor
final class EventMessageTests: XCTestCase {
  nonisolated deinit {}

  private static let today = "2999-06-10"
  private static let divisionRule = ContactWindowRule(
    sport: "*", division: "D2", ruleKind: "date_before_grade", reference: "junior", windowDate: "Jun 15", notes: nil,
    sourceUrl: "https://example.com/rule.pdf", lastVerifiedOn: "2026-12-30")
  private let templates = MockCommunicationTemplatesService()
  private let coaches = MockCoachesService()
  private let interactions = MockInteractionsService()
  private let messages = CapturingMessages()
  private var derived: [String: String] = [:]

  override func setUp() {
    super.setUp()
    let blank = AssembledMessage(subject: "", body: "Hello", requiredVariables: [])
    templates.mockAssembled = [
      "intro": blank, "update": blank,
      "event-intro": AssembledMessage(
        subject: "{{eventName}}",
        body: """
          [[firstContact|I'm {{playerName}}. ]][[sharesUpdate|{{updateHook}} ]]I'll be at {{eventName}}\
          [[schoolConfirmed| and saw that {{schoolName}} will be there]].[[firstContact| {{programNote}}]]
          """,
        requiredVariables: ["eventName", "playerName"])
    ]
    templates.mockTemplates = [
      CommunicationTemplate(
        id: "event-showcase", userId: "", name: "Showcase", type: .email, body: "", variables: nil, createdAt: "",
        updatedAt: "", slug: "event-showcase", requiredVariables: [], isPredefined: true)
    ] + ["post-event-followup", "post-camp-thanks"].map { slug in
      CommunicationTemplate(
        id: slug, userId: "", name: slug, type: .email, body: "Thank you for talking with me at {{eventName}}.", variables: nil,
        createdAt: "", updatedAt: "", slug: slug, requiredVariables: ["eventName"], isPredefined: true)
    }
  }

  private func opened(
    eventId: String = "e1", attendance: SchoolAttendance = .unknown, thanks: ThanksFor? = nil, contacts: [Interaction] = []
  ) async -> MessageGoalsViewModel {
    coaches.stubbedInteractions = contacts
    let event = EventLite(
      name: "Demo Showcase", startDate: "2999-06-20", endDate: nil, location: nil, city: nil, state: nil, url: nil, id: "e1",
      type: .showcase, schoolId: nil, registered: true)
    let composer = QuickCommunicationViewModel(
      coach: Coach(
        id: "c1", firstName: "Demo", lastName: "Coach", email: "coach@example.com", phone: "5555550100", schoolId: "s1",
        createdAt: "", updatedAt: ""),
      schoolName: "Demo State", templatesService: templates, interactionsService: interactions, coachesService: coaches,
      templateVariablesService: GoalStubRegistry(), contextService: GoalStubContext(events: [event], derived: derived),
      schoolsService: MockSchoolsService(), contactWindowService: MockContactWindowService(rules: [Self.divisionRule]),
      athleteMessagesService: messages, guardianService: MockGuardianService())
    composer.configureContext(loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "token" })
    let goals = MessageGoalsViewModel(
      composer: composer, event: EventMessage(eventId: eventId, purpose: thanks.map { .thanks($0) } ?? .invite(attendance)),
      templatesService: templates, coachesService: coaches, today: { Self.today })
    await goals.load()
    return goals
  }

  private func contact(_ type: InteractionType, _ direction: Direction) -> Interaction {
    Interaction(
      id: "i1", type: type, direction: direction, schoolId: "s1", coachId: "c1", subject: nil, content: nil, sentiment: nil,
      occurredAt: "2999-05-01T17:00:00Z", loggedBy: nil, attachments: nil, familyUnitId: "f1",
      createdAt: "2999-05-01T17:00:00Z", updatedAt: nil)
  }

  func test_eventMessage_isAFirstEmail_onlyBeforeWritingToTheCoach() async {
    let first = await opened()
    XCTAssertTrue(first.isFirstEmail)
    let later = await opened(contacts: [contact(.email, .outbound)])
    XCTAssertFalse(later.isFirstEmail)
  }

  func test_newCoach_getsAnIntroduction_thatNeedsAReasonForThisProgram() async {
    let composer = await opened().composer
    XCTAssertEqual(composer.channel, .email)
    XCTAssertEqual(composer.selectedEventId, "e1")
    XCTAssertEqual(composer.cleanSubject, "Demo Showcase")
    composer.authoredValues["programNote"] = ""
    XCTAssertTrue(composer.isSendBlocked)
    XCTAssertEqual(composer.missingInfoFields.filter(\.isRequired).map(\.id), ["programNote"])
    composer.authoredValues["programNote"] = "Your relay dropped two seconds."
    XCTAssertEqual(composer.cleanBody, "I'm Pat. I'll be at Demo Showcase. Your relay dropped two seconds.")
    XCTAssertTrue(composer.unresolvedKeys.isEmpty)
  }

  func test_coachAlreadyWrittenTo_isNotIntroducedAgain_andNeedsNews() async {
    let composer = await opened(contacts: [contact(.email, .outbound)]).composer
    XCTAssertEqual(composer.missingInfoFields.map(\.id), ["updateHook"])
    XCTAssertEqual(composer.missingInfoFields.first?.title, "What's new, like your schedule or new results")
    XCTAssertTrue(composer.isSendBlocked)
    composer.authoredValues["updateHook"] = "I swam 52.4."
    XCTAssertEqual(composer.cleanBody, "I swam 52.4. I'll be at Demo Showcase.")
  }

  func test_onlyAnEmailFromTheCoach_isStillAnIntroduction() async {
    let composer = await opened(contacts: [contact(.email, .inbound)]).composer
    XCTAssertTrue(composer.missingInfoFields.contains { $0.id == "programNote" })
  }

  func test_confirmedSchool_isClaimed_onlyWhenItIsConfirmed() async {
    let confirmed = await opened(attendance: .confirmed).composer
    XCTAssertTrue(confirmed.cleanBody.contains("will be there"))
    let unknown = await opened(attendance: .unknown).composer
    XCTAssertFalse(unknown.cleanBody.contains("will be there"))
  }

  func test_unknownPastContact_orAMissingEvent_failsInsteadOfGuessing() async {
    coaches.shouldThrowFetchInteractions = true
    let unknownContact = await opened()
    XCTAssertTrue(unknownContact.loadFailed)
    XCTAssertNil(unknownContact.start)
    coaches.shouldThrowFetchInteractions = false
    let missingEvent = await opened(eventId: "gone")
    XCTAssertTrue(missingEvent.loadFailed)
  }

  func test_followUp_thanksTheCoachForThatEvent_andIsLoggedToIt() async {
    for (kind, slug) in [(ThanksFor.event, "post-event-followup"), (.camp, "post-camp-thanks")] {
      let goals = await opened(thanks: kind, contacts: [contact(.email, .outbound)])
      XCTAssertEqual(goals.start, .goal(.thanks))
      XCTAssertEqual(goals.choices.thanks, kind)
      XCTAssertNil(goals.blocked)
      XCTAssertEqual(goals.composer.selectedTemplate?.slug, slug)
      XCTAssertEqual(goals.composer.channel, .email)
      XCTAssertEqual(goals.composer.cleanBody, "Thank you for talking with me at Demo Showcase.")
      await goals.composer.logSend(.email)
      XCTAssertEqual(interactions.lastCreatedInteractionRequest?.eventId, "e1")
    }
  }

  func test_followUp_needsItsEvent_butNotPastContacts() async {
    coaches.shouldThrowFetchInteractions = true
    let unknownContact = await opened(thanks: .event)
    XCTAssertFalse(unknownContact.loadFailed)
    let missingEvent = await opened(eventId: "gone", thanks: .event)
    XCTAssertTrue(missingEvent.loadFailed)
  }

  func test_followUp_staysAboutItsEvent() async {
    let goals = await opened(thanks: .event)
    XCTAssertEqual(goals.thanksKinds, [.event, .camp])
    XCTAssertTrue(goals.composer.usesEvent)
    XCTAssertFalse(goals.canPickEvent)
    goals.choose { $0.thanks = .camp }
    await goals.composer.logSend(.email)
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.eventId, "e1")
  }

  func test_replyDate_isStatedOnlyOnceTheirSportIsKnown() async {
    let noSport = await opened()
    XCTAssertEqual(noSport.composer.contactWindow?.status, .before)
    XCTAssertNil(noSport.replyWindow)
    derived = ["sport": "swimming"]
    let swimmer = await opened()
    XCTAssertEqual(swimmer.replyWindow?.status, .before)
  }

  func test_messageFromAnEvent_dropsThatEventAsTheNextOne() async {
    derived = ["nextEventName": "Demo Showcase", "nextEventDates": "Jun 20"]
    let composer = await opened(thanks: .event).composer
    XCTAssertEqual(composer.resolvedContext?.derived["nextEventName"], "Demo Showcase")
    XCTAssertNil(composer.messageContext?.derived["nextEventName"])
  }

  func test_eventStillGoingOn_isNotItsOwnNextEvent() {
    func event(_ id: String, _ start: String, _ end: String) -> EventLite {
      EventLite(
        name: id, startDate: start, endDate: end, location: nil, city: nil, state: nil, url: nil, id: id, type: .showcase,
        schoolId: nil, registered: true)
    }
    let now = ISO8601DateFormatter().date(from: "2027-06-12T16:00:00Z")!
    let here = event("Here", "2027-06-11", "2027-06-13")
    for (others, next) in [([event("Later", "2027-07-01", "2027-07-01")], "Later"), ([], nil)] as [([EventLite], String?)] {
      var context = ResolverContext(
        tables: [:], prefs: [:], authored: [:], derived: ["nextEventName": "Here", "nextEventDates": "Jun 11"], metrics: [],
        events: [here] + others, now: now)
      context.setEvent(here)
      XCTAssertEqual(context.derived["nextEventName"], next)
      XCTAssertEqual(context.derived["nextEventDates"], next == nil ? nil : "Jul 1")
    }
  }

  func test_contactRuleNote_statesADateOnlyFromACheckedRule() throws {
    func window(_ status: ContactStatus, checked: Bool = true) -> ContactWindowResult {
      ContactWindowResult(
        state: .open, status: status, opensOn: DateFormatting.parseDateOnly("2027-09-01"),
        rule: ContactWindowRule(
          sport: "swimming", division: "D1", ruleKind: "date_before_grade", reference: "junior", windowDate: "Sept 1", notes: nil,
          sourceUrl: checked ? "https://example.com/rule.pdf" : nil, lastVerifiedOn: checked ? "2026-12-30" : nil))
    }
    XCTAssertTrue(ContactRuleNote.text(for: window(.before)).contains("until Sep 1, 2027. You can write to them first."))
    XCTAssertEqual(ContactRuleNote.checkedRule(window(.before))?.on, "Dec 30, 2026")
    XCTAssertEqual(ContactRuleNote.text(for: window(.open)), "No reply doesn't always mean no interest.")
    for unknown in [nil, window(.unknown, checked: false)] {
      XCTAssertTrue(ContactRuleNote.text(for: unknown).hasSuffix("a coach may not be allowed to answer yet."))
      XCTAssertNil(ContactRuleNote.checkedRule(unknown))
    }
  }

  func test_sentMessage_isLoggedToItsEvent() async {
    let composer = await opened().composer
    composer.authoredValues["programNote"] = "Your relay dropped two seconds."
    let canSend = await composer.evaluateGuardrails(.email)
    XCTAssertTrue(canSend)
    XCTAssertEqual(messages.checkedNote, "Your relay dropped two seconds.")
    await composer.logSend(.email)
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.eventId, "e1")
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.coachId, "c1")
  }
}
