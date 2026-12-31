import XCTest
@testable import TheRecruitingCompass

/// A message opened from an event: the event is set, the wording fits who's being written to, and the send is logged to it.
@MainActor
final class EventMessageTests: XCTestCase {
  nonisolated deinit {}

  private static let today = "2999-06-10"
  private let templates = MockCommunicationTemplatesService()
  private let coaches = MockCoachesService()
  private let interactions = MockInteractionsService()
  private let messages = CapturingMessages()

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
    ]
  }

  private func opened(
    eventId: String = "e1", attendance: SchoolAttendance = .unknown, contacts: [Interaction] = []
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
      templateVariablesService: GoalStubRegistry(), contextService: GoalStubContext(events: [event]),
      schoolsService: MockSchoolsService(), athleteMessagesService: messages, guardianService: MockGuardianService())
    composer.configureContext(loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "token" })
    let goals = MessageGoalsViewModel(
      composer: composer, event: EventMessage(eventId: eventId, attendance: attendance), templatesService: templates,
      coachesService: coaches, today: { Self.today })
    await goals.load()
    return goals
  }

  private func contact(_ type: InteractionType, _ direction: Direction) -> Interaction {
    Interaction(
      id: "i1", type: type, direction: direction, schoolId: "s1", coachId: "c1", subject: nil, content: nil, sentiment: nil,
      occurredAt: "2999-05-01T17:00:00Z", loggedBy: nil, attachments: nil, familyUnitId: "f1",
      createdAt: "2999-05-01T17:00:00Z", updatedAt: nil)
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
