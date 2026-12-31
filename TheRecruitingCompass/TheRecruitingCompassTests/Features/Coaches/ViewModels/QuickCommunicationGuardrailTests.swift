import XCTest
@testable import TheRecruitingCompass

@MainActor
final class QuickCommunicationGuardrailTests: XCTestCase {
  nonisolated deinit {}

  private func coach() -> Coach {
    Coach(id: "c1", firstName: "Sam", lastName: "Smith", email: "s@x.com", phone: "555",
          position: "HC", schoolId: "s1", createdAt: "", updatedAt: "")
  }
  private func vm(_ stub: GuardStubMessages, guardian: MockGuardianService? = nil) -> QuickCommunicationViewModel {
    let v = QuickCommunicationViewModel(
      coach: coach(), schoolName: nil,
      templatesService: GuardStubTemplates(),
      athleteMessagesService: stub,
      guardianService: guardian ?? MockGuardianService())
    v.configureContext(loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "tok" })
    return v
  }

  // MARK: - Guardian-linked-signup lock (COPPA-adjacent)

  func test_guardianPending_hardBlocksBeforeOtherChecks() async {
    let guardian = MockGuardianService()
    guardian.mockStatus = GuardianStatus(locked: true, guardianEmailMasked: "j***@x.com", expiresAt: nil, status: "pending")
    // Would otherwise pass cleanly — proves the guardian check runs first.
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: false, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)), guardian: guardian)

    let ok = await v.evaluateGuardrails(.email)

    XCTAssertFalse(ok)
    XCTAssertNotNil(v.sendWarning)
  }

  func test_guardianConfirmed_doesNotBlock() async {
    let guardian = MockGuardianService()
    guardian.mockStatus = GuardianStatus(locked: false, guardianEmailMasked: nil, expiresAt: nil, status: "claimed")
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: false, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)), guardian: guardian)

    let ok = await v.evaluateGuardrails(.email)

    XCTAssertTrue(ok)
  }

  func test_guardianStatusCheckThrows_failsOpen() async {
    let guardian = MockGuardianService()
    guardian.shouldThrowFetchStatusError = true
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: false, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)), guardian: guardian)

    let ok = await v.evaluateGuardrails(.email)

    XCTAssertTrue(ok, "A status-check failure must never block a legit send")
  }

  func test_programNoteReused_hardBlocks() async {
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: true, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)))
    let ok = await v.evaluateGuardrails(.email)
    XCTAssertFalse(ok)
    XCTAssertNotNil(v.sendWarning)
  }

  func test_recentContact_armsThenProceeds() async {
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: false, daysSinceLastContact: 2, recentContact: true, messageCountToSchool: 1)))
    let first = await v.evaluateGuardrails(.email)
    XCTAssertFalse(first, "first tap arms + warns")
    XCTAssertNotNil(v.sendWarning)
    let second = await v.evaluateGuardrails(.email)
    XCTAssertTrue(second, "second tap proceeds")
  }

  func test_verifiedReply_skipsTheTimingWarning() async {
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: false, daysSinceLastContact: 0, recentContact: true, messageCountToSchool: 5,
      isVerifiedReply: true)))
    let ok = await v.evaluateGuardrails(.text)
    XCTAssertTrue(ok)
    XCTAssertNil(v.sendWarning)
  }

  func test_verifiedReply_neverSkipsTheReusedNoteBlock() async {
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: true, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0,
      isVerifiedReply: true)))
    let ok = await v.evaluateGuardrails(.text)
    XCTAssertFalse(ok)
  }

  func test_anOlderServersAnswer_stillDecodes_andWarns() throws {
    let json = Data(#"{"programNoteReused":false,"daysSinceLastContact":2,"recentContact":true,"messageCountToSchool":1}"#.utf8)
    XCTAssertNil(try JSONDecoder().decode(SendCheckResult.self, from: json).isVerifiedReply)
  }

  /// A message whose reason for writing could be a repeat.
  private func vmWithNote(_ stub: GuardStubMessages) async -> QuickCommunicationViewModel {
    let vm = QuickCommunicationViewModel(
      coach: coach(), templatesService: GuardStubTemplates(), templateVariablesService: GoalStubRegistry(),
      contextService: GoalStubContext(events: []), schoolsService: MockSchoolsService(), athleteMessagesService: stub,
      guardianService: MockGuardianService())
    vm.configureContext(loggedBy: "u1", familyUnitId: "f1", athleteUserId: "a1", accessToken: { "tok" })
    await vm.loadResolverInputs()
    vm.selectTemplate(CommunicationTemplate(
      id: "t", userId: "", name: "Intro", type: .email, body: "{{programNote}}", variables: nil, createdAt: "", updatedAt: ""),
      answers: ["programNote": "Your relay dropped two seconds."])
    return vm
  }

  func test_reasonThatCouldNotBeChecked_holdsTheSend_everyTime() async {
    let unchecked = SendCheckResult(
      programNoteReused: false, programNoteChecked: false, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)
    for stub in [GuardStubMessages(result: nil, error: AthleteMessagesError.server(500)), GuardStubMessages(result: unchecked)] {
      let vm = await vmWithNote(stub)
      for _ in 1...2 {
        let ok = await vm.evaluateGuardrails(.email)
        XCTAssertFalse(ok)
        XCTAssertTrue(vm.sendWarning?.hasPrefix("We couldn't check whether you've sent this reason") == true, vm.sendWarning ?? "")
      }
    }
  }

  func test_reasonWithAChangedComma_isStillChecked_butARemovedOneIsNot() async {
    for (body, isSent) in [("your relay, dropped TWO seconds!", false), ("Good luck this weekend.", true)] {
      let vm = await vmWithNote(GuardStubMessages(result: nil, error: AthleteMessagesError.server(500)))
      vm.editedBody = body
      let ok = await vm.evaluateGuardrails(.email)
      XCTAssertEqual(ok, isSent, body)
    }
  }

  func test_programNoteKey_ignoresCaseSpacingAndPunctuation_only() {
    let note = "Your staff's well-known for pitching, and I want that."
    for same in ["your staff's WELL-KNOWN for pitching, and i want that",
                 "Your staff\u{2019}s well known for pitching \u{2014} and I want that!",
                 "  Your staff's  well-known\nfor pitching,and I want that. "] {
      XCTAssertEqual(same.programNoteKey, note.programNoteKey)
    }
    XCTAssertNotEqual("I like your 2026 class".programNoteKey, "I like your 2027 class".programNoteKey)
    XCTAssertNotEqual("Pe\u{F1}a".programNoteKey, "Pena".programNoteKey)
    XCTAssertEqual("!!!".programNoteKey, "!!!")
    XCTAssertEqual("  ".programNoteKey, "")
  }

  func test_reasonCheckedByAnOlderServer_sends() async {
    let vm = await vmWithNote(GuardStubMessages(result: .init(
      programNoteReused: false, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 0)))
    let ok = await vm.evaluateGuardrails(.email)
    XCTAssertTrue(ok)
    XCTAssertNil(vm.sendWarning)
  }

  func test_checkThrows_withoutAReason_failsOpen() async {
    let v = vm(GuardStubMessages(result: nil, error: AthleteMessagesError.server(500)))
    let ok = await v.evaluateGuardrails(.email)
    XCTAssertTrue(ok)
  }

  func test_noAthlete_doesNotBlock() async {
    let v = QuickCommunicationViewModel(coach: coach(), templatesService: GuardStubTemplates(),
      athleteMessagesService: GuardStubMessages(result: .init(
        programNoteReused: true, daysSinceLastContact: nil, recentContact: false, messageCountToSchool: 9)))
    let ok = await v.evaluateGuardrails(.email)
    XCTAssertTrue(ok)
  }

  func test_selectTemplateResetsWarnAndArm() async {
    let v = vm(GuardStubMessages(result: .init(
      programNoteReused: false, daysSinceLastContact: 2, recentContact: true, messageCountToSchool: 1)))
    _ = await v.evaluateGuardrails(.email)   // arms
    v.selectTemplate(nil)
    XCTAssertNil(v.sendWarning)
    let ok = await v.evaluateGuardrails(.email)
    XCTAssertFalse(ok, "arm was reset → warns again, not proceed")
  }
}

private struct GuardStubTemplates: CommunicationTemplatesServicing {
  func fetchTemplates() async throws -> [CommunicationTemplate] { [] }
  func fetchAssembledMessages() async throws -> [String: AssembledMessage] { [:] }
  func createTemplate(formData: TemplateFormData) async throws -> CommunicationTemplate { fatalError() }
  func updateTemplate(id: String, formData: TemplateFormData) async throws -> CommunicationTemplate { fatalError() }
  func deleteTemplate(id: String) async throws {}
}
private struct GuardStubMessages: AthleteMessagesServicing {
  var result: SendCheckResult?
  var error: Error?
  func checkSend(_ input: SendCheckInput, accessToken: String?) async throws -> SendCheckResult {
    if let error { throw error }
    return result!
  }
  func logSend(_ input: LogMessageInput, accessToken: String?) async throws {}
}
