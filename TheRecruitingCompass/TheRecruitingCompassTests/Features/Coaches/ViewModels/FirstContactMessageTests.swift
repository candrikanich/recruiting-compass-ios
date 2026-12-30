import XCTest
@testable import TheRecruitingCompass

/// Writing a first text or an Instagram intro. Cases match web `MessageGoals.spec.ts`.
@MainActor
final class FirstContactMessageTests: XCTestCase {
  nonisolated deinit {}

  private let starter = "What do you look for most when you recruit someone like me?"
  private let identity = "I'm {{playerName}}[[gradYear|, class of {{gradYear}}]][[position|, {{position}}]]"
    + "[[hometown|, from {{hometown}}]]."
  private let templates = MockCommunicationTemplatesService()
  private let messages = StubMessages()
  private let interactions = MockInteractionsService()

  override func setUp() {
    super.setUp()
    templates.mockAssembled = [
      "intro": AssembledMessage(subject: "Hi", body: "{{programNote}}", requiredVariables: ["programNote"]),
      "update": AssembledMessage(subject: "Hi", body: "News", requiredVariables: []),
      "intro-dm": AssembledMessage(
        subject: "", body: "\(identity)\n\n{{programNote}}\n\nFilm: {{videoLink}}\n\n{{questionBack}}",
        requiredVariables: ["playerName", "programNote"])
    ]
    templates.mockTemplates = [
      CommunicationTemplate(
        id: "event-showcase", userId: "", name: "", type: .email, body: "", variables: nil, createdAt: "",
        updatedAt: "", slug: "event-showcase", requiredVariables: [], isPredefined: true),
      CommunicationTemplate(
        id: "text-first", userId: "", name: "", type: .message,
        body: "\(identity) Thanks for the OK to text. {{updateHook}}\n{{questionBack}}", variables: nil,
        createdAt: "", updatedAt: "", slug: "text-first", requiredVariables: ["playerName", "updateHook"],
        isPredefined: true)
    ]
  }

  private func makeGoals(
    email: String? = nil, phone: String? = nil, instagram: String? = "@coachsmith",
    context: IdentityContext = IdentityContext(), isParent: Bool = false) async -> MessageGoalsViewModel {
    let composer = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: email, phone: phone,
                   position: "Head coach", schoolId: "s1", instagramHandle: instagram, createdAt: "", updatedAt: ""),
      schoolName: "Lakeshore University", templatesService: templates, interactionsService: interactions,
      coachesService: MockCoachesService(), templateVariablesService: IdentityRegistry(), contextService: context,
      schoolsService: MockSchoolsService(), athleteMessagesService: messages, guardianService: MockGuardianService())
    composer.configureContext(loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "tok" })
    let goals = MessageGoalsViewModel(
      composer: composer, templatesService: templates, coachesService: MockCoachesService(),
      today: { "2999-06-10" })
    goals.isParent = isParent
    await goals.load()
    return goals
  }

  private func kinds(_ goals: MessageGoalsViewModel) -> [String] {
    goals.composer.firstContactIssues.map(\.kind)
  }

  // MARK: - Instagram intro

  func test_instagramOnly_offersTheIntro_andWritesIt() async {
    let goals = await makeGoals()
    XCTAssertEqual(goals.goals, [.intro])
    goals.begin(.intro)
    XCTAssertEqual(goals.composer.channel, .dm)
    goals.composer.authoredValues["programNote"] = "Your sprint group dropped time all season."
    XCTAssertEqual(goals.composer.cleanBody, """
      I'm Lee Park, class of 2028, 100 Butterfly, from Mesa, AZ.

      Your sprint group dropped time all season.

      Film: https://hudl.example/v/1

      \(starter)
      """)
    XCTAssertEqual(kinds(goals), [])
    XCTAssertFalse(goals.composer.isSendBlocked)
    XCTAssertEqual(goals.composer.instagramURL?.absoluteString, "https://instagram.com/coachsmith")
  }

  func test_noInstagram_orNoWording_offersNoDirectMessage() async {
    let withoutHandle = await makeGoals(email: "s@x.com", instagram: nil)
    withoutHandle.begin(.intro)
    XCTAssertEqual(withoutHandle.channels, [.email])
    templates.mockAssembled["intro-dm"] = nil
    let withoutWording = await makeGoals()
    XCTAssertEqual(withoutWording.goals, [])
    XCTAssertFalse(withoutWording.loadFailed)
  }

  func test_switchingFromEmail_keepsTheReason() async {
    let goals = await makeGoals(email: "s@x.com")
    goals.begin(.intro)
    XCTAssertEqual(goals.channels, [.email, .dm])
    XCTAssertEqual(kinds(goals), [], "an email isn't held to a first message's rules")
    goals.composer.authoredValues["programNote"] = "Your relay depth."
    goals.setChannel(.dm)
    XCTAssertTrue(goals.composer.cleanBody.contains("Your relay depth."))
    XCTAssertTrue(goals.composer.cleanBody.hasSuffix(starter))
  }

  func test_directMessage_isLoggedAsOne() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Your relay depth."
    let allowed = await goals.composer.evaluateGuardrails(.dm)
    XCTAssertTrue(allowed)
    await goals.composer.logMessageSend(.dm)
    await goals.composer.logSend(.dm)
    XCTAssertEqual(messages.logged?.channel, "dm")
    XCTAssertEqual(messages.logged?.templateSlug, "intro-dm")
    XCTAssertNil(messages.logged?.subject)
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.type, "dm")
    XCTAssertEqual(interactions.lastCreatedInteractionRequest?.content, goals.composer.cleanBody)
  }

  func test_aReasonSentToAnotherProgram_stillBlocks() async {
    messages.programNoteReused = true
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Your relay depth."
    let allowed = await goals.composer.evaluateGuardrails(.dm)
    XCTAssertFalse(allowed)
    XCTAssertEqual(messages.checkedNote, "Your relay depth.")
    XCTAssertTrue(goals.composer.sendWarning?.contains("already sent to another program") == true)
  }

  func test_aRecentMessage_asksForAnotherTapOnTheButtonShown() async {
    messages.recentContact = true
    let goals = await makeGoals()
    goals.begin(.intro)
    let first = await goals.composer.evaluateGuardrails(.dm)
    XCTAssertFalse(first)
    XCTAssertTrue(goals.composer.sendWarning?.contains("Tap Copy and open Instagram again") == true)
    let second = await goals.composer.evaluateGuardrails(.dm)
    XCTAssertTrue(second)
  }

  func test_directMessage_hasInstagramsLimit() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.editedBody = String(repeating: "a", count: 1000)
    XCTAssertFalse(goals.composer.textBodyOverLimit)
    goals.composer.editedBody = String(repeating: "a", count: 1003)
    XCTAssertEqual(goals.composer.textOverLimitCount, 3)
    XCTAssertTrue(goals.composer.isSendBlocked)
  }

  // MARK: - First text

  func test_firstText_saysWhoItIs_andStillNeedsNews() async {
    let goals = await makeGoals(phone: "4405550134", instagram: nil)
    goals.begin(.update)
    XCTAssertFalse(goals.composer.isFirstContact)
    goals.choose { $0.firstText = true }
    XCTAssertTrue(goals.composer.isSendBlocked)
    goals.composer.authoredValues["updateHook"] = "I went 52.1 on Saturday."
    XCTAssertEqual(goals.composer.cleanBody, """
      I'm Lee Park, class of 2028, 100 Butterfly, from Mesa, AZ. Thanks for the OK to text. I went 52.1 on Saturday.
      \(starter)
      """)
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  // MARK: - Closing question and warnings

  func test_closingQuestion_canBePickedWrittenOrCleared_withoutBlocking() async throws {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Your relay depth."
    let row = try XCTUnwrap(goals.composer.missingInfoFields.first { $0.id == "questionBack" })
    XCTAssertEqual(row.suggestions.count, 4)
    XCTAssertTrue(row.suggestions.contains("What should I work on now if I want to compete at Lakeshore University?"))
    XCTAssertFalse(row.isRequired)

    goals.composer.authoredValues["questionBack"] = ""
    XCTAssertEqual(kinds(goals), ["noClosingQuestion"])
    XCTAssertFalse(goals.composer.isSendBlocked)

    goals.composer.authoredValues["questionBack"] = "Can I get a scholarship offer?"
    XCTAssertEqual(kinds(goals), ["asksForOffer"])
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  func test_identityEditedOut_warnsWithoutBlocking() async {
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.composer.editedBody = "Hi coach, love your team. What should I work on?"
    XCTAssertEqual(kinds(goals), ["identityMissing"])
    XCTAssertFalse(goals.composer.isSendBlocked)
  }

  // MARK: - Missing details

  func test_eachMissingDetail_isNamedWithItsPage_andLeavesNoGap() async {
    struct Case {
      let context: IdentityContext
      let title: String
      let page: ProfilePage
    }
    let cases = [
      Case(context: IdentityContext(gradYear: nil), title: "Grad year", page: .basics),
      Case(context: IdentityContext(position: nil), title: "Position / event", page: .athletics),
      Case(context: IdentityContext(city: nil), title: "Hometown city", page: .homeLocation),
      Case(context: IdentityContext(state: nil), title: "Hometown state", page: .homeLocation),
      Case(context: IdentityContext(film: nil), title: "Film link", page: .athletics)
    ]
    for testCase in cases {
      let (title, page) = (testCase.title, testCase.page)
      let goals = await makeGoals(context: testCase.context)
      goals.begin(.intro)
      goals.composer.authoredValues["programNote"] = "Your relay depth."
      XCTAssertEqual(goals.composer.profileGaps.map(\.titles), [[title]])
      XCTAssertEqual(goals.composer.profileGaps.map(\.page), [page])
      XCTAssertFalse(goals.composer.isSendBlocked, title)
      XCTAssertFalse(goals.composer.cleanBody.contains("{{"), title)
      XCTAssertFalse(goals.composer.cleanBody.contains(", ."), title)
      XCTAssertEqual(kinds(goals), [], title)
    }
  }

  func test_aMissingName_holdsTheSend_andSaysWhereToAddIt() async throws {
    let goals = await makeGoals(context: IdentityContext(name: nil))
    goals.begin(.intro)
    goals.composer.authoredValues["programNote"] = "Your relay depth."
    XCTAssertTrue(goals.composer.isSendBlocked)
    XCTAssertEqual(goals.composer.missingRequiredNames, ["Full name"])
    let row = try XCTUnwrap(goals.composer.missingInfoFields.first { $0.id == "playerName" })
    XCTAssertEqual(row.editor, .profile(.name))
    XCTAssertTrue(row.isRequired)
    XCTAssertFalse(row.editableByParent, "the athlete's name is on their own account")
  }

  // MARK: - Analytics

  func test_analytics_sayItWasADirectMessage() async {
    let harness = AnalyticsHarness()
    defer { harness.restore() }
    let goals = await makeGoals()
    goals.begin(.intro)
    goals.handedOff()
    let sent = harness.transport.events.last?.properties
    XCTAssertEqual(sent?["channel"] as? String, "dm")
    XCTAssertEqual(sent?["variant"] as? String, "intro-dm")
    XCTAssertNil(sent?["closing"], "the email's options aren't in this message")
  }
}

private final class StubMessages: AthleteMessagesServicing, @unchecked Sendable {
  var programNoteReused = false
  var recentContact = false
  private(set) var checkedNote: String?
  private(set) var logged: LogMessageInput?

  func checkSend(_ input: SendCheckInput, accessToken: String?) async throws -> SendCheckResult {
    checkedNote = input.programNote
    return SendCheckResult(
      programNoteReused: programNoteReused, daysSinceLastContact: recentContact ? 1 : nil,
      recentContact: recentContact, messageCountToSchool: 0)
  }

  func logSend(_ input: LogMessageInput, accessToken: String?) async throws { logged = input }
}

private struct IdentityRegistry: TemplateVariablesServicing {
  func fetchRegistry() async throws -> [TemplateVariableDef] {
    func define(
      _ key: String, _ label: String, _ source: VariableSourceType, _ path: String? = nil) -> TemplateVariableDef {
      TemplateVariableDef(key: key, label: label, category: "", sourceType: source, sourcePath: path)
    }
    return [
      define("playerName", "Full name", .column, "column:users.full_name"),
      define("gradYear", "Grad year", .column, "column:users.graduation_year"),
      define("position", "Position / event", .computed),
      define("hometownCity", "Hometown city", .column, "pref:location.city"),
      define("hometownState", "Hometown state", .column, "pref:location.state"),
      define("hometown", "Hometown", .computed),
      define("videoLink", "Film link", .computed),
      define("programNote", "Program note", .authored),
      define("updateHook", "What's new", .authored),
      define("questionBack", "Your question", .authored)
    ]
  }
}

private struct IdentityContext: TemplateContextProviding {
  var name: String? = "Lee Park"
  var gradYear: String? = "2028"
  var position: String? = "100 Butterfly"
  var city: String? = "Mesa"
  var state: String? = "AZ"
  var film: String? = "https://hudl.example/v/1"

  func buildContext(coach: Coach, school: School?, athleteUserId: String?,
                    authored: [String: String], now: Date) async -> ResolverContext {
    ResolverContext(
      tables: ["users": ["full_name": name, "graduation_year": gradYear].compactMapValues { $0 }],
      prefs: [:], locationPrefs: ["city": city, "state": state].compactMapValues { $0 }, authored: authored,
      derived: ["position": position, "videoLink": film].compactMapValues { $0 }, metrics: [], events: [], now: now)
  }
}
