import XCTest
@testable import TheRecruitingCompass

@MainActor
final class CoachTextReplyViewModelTests: XCTestCase {
  nonisolated deinit {}

  private static let now = ISO8601DateFormatter().date(from: "2999-06-10T18:00:00Z")!
  private let templates = MockCommunicationTemplatesService()
  private let coaches = MockCoachesService()
  private let interactions = MockInteractionsService()
  private let messages = ReplyMessages()

  override func setUp() {
    super.setUp()
    templates.mockTemplates = [
      text(.interest, "Thanks. {{programDetail}}[[questionBack| {{questionBack}}]][[callTime| Talk {{callTime}}?]]",
           ["programDetail"]),
      text(.question, "{{answerTheirQuestion}} {{programDetail}}[[callTime| Talk {{callTime}}?]]",
           ["answerTheirQuestion", "programDetail"]),
      text(.callConfirm, "{{callTime}} works. {{programDetail}}", ["callTime", "programDetail"]),
      text(.callAlternative, "Could we do {{callTime}}? {{programDetail}}", ["callTime", "programDetail"]),
      text(.invite, "Thanks for the invite[[eventName| to {{eventName}}]]. {{programDetail}} {{questionBack}}",
           ["eventName", "programDetail", "questionBack"])
    ]
  }

  private func text(_ reply: CoachTextReply, _ body: String, _ required: [String]) -> CommunicationTemplate {
    CommunicationTemplate(
      id: reply.slug, userId: "", name: reply.slug, type: .message, body: body, variables: nil, createdAt: "",
      updatedAt: "", slug: reply.slug, requiredVariables: required, isPredefined: true)
  }

  private func contact(_ direction: Direction, _ when: String, type: InteractionType = .text) -> Interaction {
    Interaction(
      id: "\(direction)-\(when)", type: type, direction: direction, schoolId: "s1", coachId: "c1", subject: nil,
      content: nil, sentiment: nil, occurredAt: when, loggedBy: nil, attachments: nil, familyUnitId: "f1",
      createdAt: when, updatedAt: nil)
  }

  private func makeReply(isParent: Bool = false, email: String? = nil, registry: ReplyRegistry = ReplyRegistry())
    async -> CoachTextReplyViewModel {
    let composer = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: email, phone: "4405550134",
                   position: "Head coach", schoolId: "s1", createdAt: "", updatedAt: ""),
      schoolName: "Duke University", templatesService: templates, interactionsService: interactions,
      coachesService: coaches, templateVariablesService: registry, contextService: ReplyContext(),
      schoolsService: MockSchoolsService(), athleteMessagesService: messages, guardianService: MockGuardianService())
    let reply = CoachTextReplyViewModel(
      composer: composer, interactionsService: interactions, coachesService: coaches, now: { Self.now })
    reply.configure(
      loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", isParent: isParent, accessToken: { "tok" })
    await reply.load()
    return reply
  }

  private func fill(_ reply: CoachTextReplyViewModel, _ field: CoachTextReplyViewModel.Field, _ answer: String) {
    reply.composer.authoredValues[field.rawValue] = answer
  }

  private func setCall(_ reply: CoachTextReplyViewModel) {
    (reply.callDay, reply.callTime, reply.callZone) = ("Thursday", "6 PM", "ET")
  }

  // MARK: - Each scenario

  func test_interest_forAPhoneOnlyCoach_isATextWithOptionalExtras() async {
    let reply = await makeReply()
    XCTAssertFalse(reply.loadFailed)
    reply.pick(.interest)
    XCTAssertEqual(reply.composer.channel, .text)
    XCTAssertEqual(reply.blocker, .field(.programDetail))
    fill(reply, .programDetail, "Your team plays hard.")
    XCTAssertNil(reply.blocker)
    XCTAssertEqual(reply.composer.messageBody, "Thanks. Your team plays hard.")
    setCall(reply)
    XCTAssertEqual(reply.composer.messageBody, "Thanks. Your team plays hard. Talk Thursday at 6 PM ET?")
    XCTAssertTrue(reply.canHandOff)
  }

  func test_hints_followTheEditedText_andNeverHoldIt() async {
    let reply = await makeReply()
    reply.pick(.interest)
    XCTAssertEqual(reply.hints, [], "nothing to judge until the blanks are filled")
    fill(reply, .programDetail, "Your team plays hard.")
    XCTAssertEqual(reply.hints, [.short])
    XCTAssertTrue(reply.canHandOff)
    reply.composer.editedBody = "Thanks Coach! When can we talk?"
    XCTAssertEqual(reply.hints, [])
  }

  func test_question_needsAnAnswerFirst() async {
    let reply = await makeReply()
    reply.pick(.question)
    XCTAssertEqual(reply.blocker, .field(.answerTheirQuestion))
    fill(reply, .answerTheirQuestion, "Yes.")
    XCTAssertEqual(reply.blocker, .field(.programDetail))
  }

  func test_call_asksWhetherTheTimeWorks_thenForTheTime() async {
    let reply = await makeReply()
    reply.pick(.call)
    XCTAssertEqual(reply.blocker, .callAnswer)
    XCTAssertFalse(reply.canHandOff)
    reply.answerCall(timeWorks: true)
    XCTAssertEqual(reply.blocker, .callTime)
    setCall(reply)
    fill(reply, .programDetail, "Your team plays hard.")
    XCTAssertEqual(reply.composer.messageBody, "Thursday at 6 PM ET works. Your team plays hard.")
    reply.answerCall(timeWorks: false)
    XCTAssertEqual(reply.blocker, .callTime, "the time that worked is not the one to offer instead")
    XCTAssertFalse(reply.canHandOff)
  }

  func test_invite_needsTheEventALineAndAQuestion() async {
    let reply = await makeReply()
    reply.pick(.invite)
    fill(reply, .eventName, "your June camp")
    fill(reply, .programDetail, "Your team plays hard.")
    XCTAssertEqual(reply.blocker, .field(.questionBack))
    XCTAssertFalse(reply.canHandOff)
    fill(reply, .questionBack, "Is it drills?")
    XCTAssertEqual(reply.composer.messageBody, "Thanks for the invite to your June camp. Your team plays hard. Is it drills?")
    XCTAssertTrue(reply.canHandOff)
  }

  func test_aHalfFinishedCallTime_isNeverDroppedQuietly() async {
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    reply.callDay = "Thursday"
    XCTAssertEqual(reply.blocker, .callTime)
    reply.callDay = ""
    XCTAssertNil(reply.blocker)
  }

  func test_nothingIsPrefilled() async {
    let reply = await makeReply()
    for said in CoachTextReplyViewModel.Said.allCases {
      reply.pick(said)
      if said == .call { reply.answerCall(timeWorks: true) }
      for field in reply.fields { XCTAssertNil(reply.composer.authoredValues[field.rawValue].nonBlankTrimmed) }
      XCTAssertEqual([reply.callDay, reply.callTime, reply.callZone], ["", "", ""])
      XCTAssertFalse(reply.canHandOff)
    }
  }

  func test_pickingAgain_keepsAnswers_butAnotherScenarioKeepsOnlyTheProgramLine() async {
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    fill(reply, .questionBack, "What do you look for?")
    reply.pick(.interest)
    XCTAssertEqual(reply.composer.authoredValues["questionBack"], "What do you look for?")
    reply.pick(.invite)
    XCTAssertEqual(reply.composer.authoredValues["programDetail"], "Your team plays hard.")
    XCTAssertNil(reply.composer.authoredValues["questionBack"])
  }

  // MARK: - Nothing unfinished leaves the app

  func test_typedMarkup_holdsTheSend() async {
    let reply = await makeReply()
    reply.pick(.interest)
    for body in ["Hi {{ name }}", "Hi [[x", "Hi {{programDetail}}", "  "] {
      reply.composer.editedBody = body
      XCTAssertFalse(reply.canHandOff, body)
      let clear = await reply.clearToHandOff()
      XCTAssertFalse(clear, body)
    }
    XCTAssertNil(messages.checked)
  }

  func test_aBlankLeftInTheText_holdsTheSend_andSaysWhich() async {
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    XCTAssertNil(reply.blockedReason)
    reply.composer.editedBody = "Thanks. Could we talk [your time]?"
    XCTAssertFalse(reply.canHandOff)
    XCTAssertEqual(reply.blockedReason?.contains("[your time]"), true)
  }

  func test_namingAnotherSchool_isAFairAnswer() async {
    let reply = await makeReply()
    reply.pick(.question)
    fill(reply, .answerTheirQuestion, "I'm also talking to Lakeshore University.")
    fill(reply, .programDetail, "Your team plays hard.")
    XCTAssertEqual(reply.composer.otherSchools, [], "loading them would block this answer")
    XCTAssertNil(reply.blockedReason)
    XCTAssertTrue(reply.canHandOff)
  }

  func test_missingTemplatesOrVariables_failTheLoad() async {
    let noRegistry = await makeReply(registry: ReplyRegistry(keys: ["questionBack"]))
    XCTAssertTrue(noRegistry.loadFailed)
    templates.mockTemplates.removeLast()
    let noInvite = await makeReply()
    XCTAssertTrue(noInvite.loadFailed)
  }

  // MARK: - Parent

  func test_parent_cannotWriteTheAthletesLines_orSendWithoutConfirming() async {
    let reply = await makeReply(isParent: true)
    reply.pick(.interest)
    XCTAssertTrue(reply.isLocked(.programDetail))
    XCTAssertTrue(reply.isLocked(.answerTheirQuestion))
    XCTAssertFalse(reply.isLocked(.questionBack))
    XCTAssertNil(reply.blocker, "a locked row never traps a parent")
    XCTAssertFalse(reply.canHandOff)

    reply.composer.editedBody = "Thanks, Coach."
    let unconfirmed = await reply.clearToHandOff()
    XCTAssertFalse(unconfirmed)
    XCTAssertNil(messages.checked)
    reply.parentConfirmed = true
    let confirmed = await reply.clearToHandOff()
    XCTAssertTrue(confirmed)

    reply.pick(.question)
    XCTAssertTrue(reply.needsParentConfirmation, "asked again for the next reply")
  }

  func test_athlete_isNeverAskedToConfirm() async {
    let reply = await makeReply()
    XCTAssertFalse(reply.needsParentConfirmation)
  }

  // MARK: - The coach's text in the history

  func test_theCoachsText_isLoggedOnce_howeverOftenTheyGoBack() async {
    let reply = await makeReply()
    reply.pick(.interest)
    async let first: Void = reply.logCoachText()
    async let second: Void = reply.logCoachText()
    _ = await (first, second)
    reply.pick(.question)
    await reply.logCoachText()
    XCTAssertEqual(interactions.createInteractionCallCount, 1)
    let logged = interactions.lastCreatedInteractionRequest
    XCTAssertEqual(logged?.direction, "inbound")
    XCTAssertEqual(logged?.type, "text")
    XCTAssertEqual(logged?.coachId, "c1")
  }

  func test_aTextAlreadyInTheHistory_isNotLoggedAgain() async {
    coaches.stubbedInteractions = [contact(.inbound, "2999-06-09T18:00:00Z")]
    let reply = await makeReply()
    reply.pick(.interest)
    await reply.logCoachText()
    XCTAssertEqual(interactions.createInteractionCallCount, 0)
    XCTAssertFalse(reply.couldNotLogCoachText)
  }

  func test_isAlreadyLogged() {
    func logged(_ contacts: [Interaction]) -> Bool { CoachTextReply.isAlreadyLogged(in: contacts, now: Self.now) }
    let yesterday = contact(.inbound, "2999-06-09T18:00:00Z")
    XCTAssertTrue(logged([yesterday]))
    XCTAssertTrue(logged([contact(.outbound, "2999-06-01T18:00:00Z"), yesterday]))
    XCTAssertFalse(logged([]))
    XCTAssertFalse(logged([yesterday, contact(.outbound, "2999-06-09T19:00:00Z")]), "already answered")
    XCTAssertFalse(logged([contact(.inbound, "2999-05-01T18:00:00Z")]), "too old to be this one")
    XCTAssertFalse(logged([contact(.inbound, "2999-06-11T18:00:00Z")]), "hasn't happened yet")
    XCTAssertFalse(logged([contact(.inbound, "2999-06-09T18:00:00Z", type: .email)]))
  }

  func test_aFailedLog_saysSo_andIsTriedAgainBeforeSending() async {
    coaches.shouldThrowFetchInteractions = true
    let reply = await makeReply()
    reply.pick(.interest)
    await reply.logCoachText()
    XCTAssertTrue(reply.couldNotLogCoachText)
    XCTAssertEqual(interactions.createInteractionCallCount, 0, "unsure whether it's there, so no duplicate")

    coaches.shouldThrowFetchInteractions = false
    fill(reply, .programDetail, "Your team plays hard.")
    let clear = await reply.clearToHandOff()
    XCTAssertTrue(clear)
    XCTAssertEqual(interactions.createInteractionCallCount, 1)
    XCTAssertFalse(reply.couldNotLogCoachText)
  }

  // MARK: - Send check and logging the reply

  func test_theCheck_saysWhichCoachAndReply_andAVerifiedReplySkipsTheTimingWarning() async {
    messages.result = .init(
      programNoteReused: false, daysSinceLastContact: 0, recentContact: true, messageCountToSchool: 4,
      isVerifiedReply: true)
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    let clear = await reply.clearToHandOff()
    XCTAssertTrue(clear)
    XCTAssertEqual(messages.checked?.coachId, "c1")
    XCTAssertEqual(messages.checked?.templateSlug, "text-reply-interest")
    XCTAssertNil(messages.checked?.programNote)
  }

  func test_anUnverifiedReply_stillWarnsOnce() async {
    messages.result = .init(
      programNoteReused: false, daysSinceLastContact: 0, recentContact: true, messageCountToSchool: 4)
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    let first = await reply.clearToHandOff()
    XCTAssertFalse(first)
    XCTAssertEqual(reply.warning?.contains("tap again"), true)
    let second = await reply.clearToHandOff()
    XCTAssertTrue(second)
  }

  func test_aReplyChangedDuringTheCheck_doesNotLeaveTheApp() async {
    let reply = await makeReply()
    reply.pick(.interest)
    for changed in ["", "Your team is fun to watch."] {
      fill(reply, .programDetail, "Your team plays hard.")
      messages.duringCheck = { self.fill(reply, .programDetail, changed) }
      let clear = await reply.clearToHandOff()
      XCTAssertFalse(clear, "changed to '\(changed)'")
    }
  }

  func test_copying_logsNothingUntilTheySayItWasSent() async {
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    _ = await reply.clearToHandOff()
    reply.handedOff()
    XCTAssertTrue(reply.isWaitingToHear)
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.direction, "inbound")
    XCTAssertTrue(messages.logged.isEmpty)

    reply.notSent()
    XCTAssertFalse(reply.isWaitingToHear)
    XCTAssertTrue(messages.logged.isEmpty)

    reply.handedOff()
    let isLogged = await reply.logSent()
    XCTAssertTrue(isLogged)
    XCTAssertEqual(messages.logged.map(\.templateSlug), ["text-reply-interest"])
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.direction, "outbound")
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.content, "Thanks. Your team plays hard.")
  }

  func test_editingAfterCopying_stopsAskingAboutTheOldText() async {
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    reply.handedOff()
    reply.composer.editedBody = "Something else."
    XCTAssertFalse(reply.isWaitingToHear)
  }

  func test_aFailedSentLog_canBeRetried_withoutCountingTheMessageTwice() async {
    let reply = await makeReply()
    reply.pick(.interest)
    fill(reply, .programDetail, "Your team plays hard.")
    reply.handedOff()
    interactions.shouldSucceed = false
    let failed = await reply.logSent()
    XCTAssertFalse(failed)
    XCTAssertTrue(reply.isWaitingToHear)
    XCTAssertNotNil(reply.composer.errorMessage)
    interactions.shouldSucceed = true
    let retried = await reply.logSent()
    XCTAssertTrue(retried)
    XCTAssertEqual(messages.logged.count, 1)
  }
}

final class ReplyMessages: AthleteMessagesServicing, @unchecked Sendable {
  var result = SendCheckResult(
    programNoteReused: false, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)
  var duringCheck: (@MainActor () -> Void)?
  private(set) var checked: SendCheckInput?
  private(set) var logged: [LogMessageInput] = []

  func checkSend(_ input: SendCheckInput, accessToken: String?) async throws -> SendCheckResult {
    checked = input
    await duringCheck?()
    return result
  }
  func logSend(_ input: LogMessageInput, accessToken: String?) async throws { logged.append(input) }
}

struct ReplyRegistry: TemplateVariablesServicing {
  var keys = ["programDetail", "callTime", "questionBack", "answerTheirQuestion"]
  func fetchRegistry() async throws -> [TemplateVariableDef] {
    keys.map {
      TemplateVariableDef(key: $0, label: $0, category: "authored", sourceType: .authored, isRequiredDefault: false)
    }
  }
}

struct ReplyContext: TemplateContextProviding {
  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    ResolverContext(tables: [:], prefs: [:], authored: authored, derived: [:], metrics: [], events: [], now: now)
  }
}
