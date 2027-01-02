import XCTest
@testable import TheRecruitingCompass

/// ios#1120: the Email or Text button that opened the composer decides how each message starts.
extension MessageGoalsViewModelTests {
  private var emailNotice: String { "This message can't be sent as a text, so it's written as an email." }
  private var instagramNotice: String { "This message can't be sent as a text, so it's written for Instagram." }

  private func tapped(
    _ channel: MessageGoalsViewModel.Channel?, email: String? = "s@x.com", phone: String? = "4405550134",
    events: [EventLite] = []
  ) async -> MessageGoalsViewModel {
    let goals = await makeGoals(email: email, phone: phone, events: events)
    goals.tapped = channel
    return goals
  }

  // MARK: - Text

  func test_textTapped_update_startsOnText_includingAFirstText() async {
    let goals = await tapped(.text)
    goals.begin(.update)
    XCTAssertEqual(goals.composer.channel, .text)
    XCTAssertNil(goals.noTextNotice)
    goals.choose { $0.firstText = true }
    XCTAssertEqual(goals.composer.channel, .text)
    XCTAssertTrue(goals.composer.isFirstContact)
    XCTAssertEqual(goals.composer.selectedTemplate?.slug, "text-first")
  }

  func test_textTapped_isRememberedUntilTheChoiceThatHasAText() async {
    let goals = await tapped(.text)
    goals.begin(.thanks)
    XCTAssertNil(goals.noTextNotice, "nothing chosen yet, so nothing to say")
    goals.choose { $0.thanks = .call }
    XCTAssertEqual(goals.composer.channel, .text)
    XCTAssertEqual(goals.composer.selectedTemplate?.slug, "text-post-call")
    XCTAssertNil(goals.noTextNotice)
  }

  func test_textTapped_aChoiceWithNoText_saysSo_andTheNextOneWithATextGoesBack() async {
    let goals = await tapped(.text, events: [event("today", Self.today)])
    goals.begin(.invite)
    XCTAssertNil(goals.noTextNotice, "no event chosen yet")
    goals.choose { $0.event = .schedule }
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertEqual(goals.noTextNotice, emailNotice)
    goals.choose { $0.event = .saved("today") }
    XCTAssertEqual(goals.composer.channel, .text)
    XCTAssertNil(goals.noTextNotice)
  }

  func test_textTapped_reply_saysItIsAnEmail() async {
    let goals = await tapped(.text)
    goals.begin(.reply)
    XCTAssertNil(goals.noTextNotice)
    goals.choose { $0.reply = .answer }
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertEqual(goals.noTextNotice, emailNotice)
  }

  func test_textTapped_intro_saysItIsAnEmail() async {
    let goals = await tapped(.text)
    goals.begin(.intro)
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertEqual(goals.noTextNotice, emailNotice)
  }

  func test_textTapped_introWithOnlyInstagram_saysItIsForInstagram() async {
    templates.mockAssembled["intro-dm"] = AssembledMessage(subject: "", body: "Hi", requiredVariables: [])
    let composer = QuickCommunicationViewModel(
      coach: Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: nil, phone: "4405550134",
                   position: "Head coach", schoolId: "s1", instagramHandle: "coachsam", createdAt: "", updatedAt: ""),
      schoolName: "Duke University", templatesService: templates, templateVariablesService: GoalStubRegistry(),
      contextService: GoalStubContext(events: []), schoolsService: schools,
      athleteMessagesService: CapturingMessages(), guardianService: MockGuardianService())
    let goals = MessageGoalsViewModel(
      composer: composer, templatesService: templates, coachesService: coaches, today: { Self.today })
    await goals.load()
    goals.tapped = .text
    goals.begin(.intro)
    XCTAssertEqual(goals.composer.channel, .dm)
    XCTAssertEqual(goals.noTextNotice, instagramNotice)
  }

  func test_textTapped_blankMessage_startsOnText() async {
    let goals = await tapped(.text)
    goals.beginOwn()
    XCTAssertEqual(goals.composer.channel, .text)
    XCTAssertNil(goals.noTextNotice)
  }

  /// A saved template's row already says Email or Text.
  func test_textTapped_aSavedEmailTemplate_staysAnEmail_withNoNotice() async {
    let goals = await tapped(.text)
    goals.beginSaved(ownTemplate(.email))
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertNil(goals.noTextNotice)
  }

  // MARK: - Email, and openers that ask for neither

  func test_emailTapped_startsOnEmail() async {
    let goals = await tapped(.email)
    goals.beginOwn()
    XCTAssertEqual(goals.composer.channel, .email)
    goals.begin(.update)
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertNil(goals.noTextNotice)
  }

  func test_noButton_startsOnEmail() async {
    let goals = await tapped(nil)
    goals.beginOwn()
    XCTAssertEqual(goals.composer.channel, .email)
    goals.begin(.update)
    XCTAssertEqual(goals.composer.channel, .email)
    goals.begin(.intro)
    XCTAssertNil(goals.noTextNotice)
  }

  // MARK: - One way to reach the coach

  func test_phoneOnly_textTapped_startsOnText() async {
    let goals = await tapped(.text, email: nil)
    goals.begin(.update)
    XCTAssertEqual(goals.composer.channel, .text)
    XCTAssertNil(goals.noTextNotice)
    goals.beginOwn()
    XCTAssertEqual(goals.composer.channel, .text)
  }

  func test_phoneOnly_noButton_blankMessage_startsOnText() async {
    let goals = await tapped(nil, email: nil)
    goals.beginOwn()
    XCTAssertEqual(goals.composer.channel, .text)
  }

  func test_emailOnly_staysOnEmail_evenAskedForAText() async {
    let goals = await tapped(.text, phone: nil)
    goals.beginOwn()
    XCTAssertEqual(goals.composer.channel, .email)
    goals.begin(.intro)
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertNil(goals.noTextNotice, "there's no number to text")
  }

  // MARK: - Send as

  func test_sendAs_beatsTheButton_forTheRestOfThatMessage() async {
    let goals = await tapped(.text)
    goals.begin(.thanks)
    goals.choose { $0.thanks = .call }
    goals.setChannel(.email)
    XCTAssertEqual(goals.composer.channel, .email)
    goals.choose { $0.thanks = .visit }
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertNil(goals.noTextNotice)
    goals.begin(.update)
    XCTAssertEqual(goals.composer.channel, .text, "a new message starts from the button again")
  }

  func test_sendAsText_thenAChoiceWithNoText_saysSo() async {
    let goals = await tapped(.email)
    goals.begin(.thanks)
    goals.choose { $0.thanks = .call }
    goals.setChannel(.text)
    goals.choose { $0.thanks = .event }
    XCTAssertEqual(goals.composer.channel, .email)
    XCTAssertEqual(goals.noTextNotice, emailNotice)
  }
}
