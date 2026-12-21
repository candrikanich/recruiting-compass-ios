import XCTest
@testable import TheRecruitingCompass

@MainActor
final class AssignCoachViewModelTests: XCTestCase {
  private var inbox: StubInboxService!
  private var interactions: ScriptedInteractionsService!

  override func setUp() async throws {
    inbox = StubInboxService()
    interactions = ScriptedInteractionsService()
    interactions.schools = [InboxFixtures.school(id: "s1", name: "State University"), InboxFixtures.school(id: "s2", name: "Tech")]
    interactions.coaches = [
      InboxFixtures.coach(id: "c1", first: "Jordan", last: "Hale", schoolId: "s1"),
      InboxFixtures.coach(id: "c2", first: "Ari", last: "Cole", schoolId: "s2")
    ]
  }

  private func makeModel(
    _ lead: ProfileLead = InboxFixtures.lead(), familyUnitId: String? = "f1", userId: String? = "u1"
  ) -> AssignCoachViewModel {
    AssignCoachViewModel(
      lead: lead, familyUnitId: familyUnitId, userId: userId, inboxService: inbox, interactionsService: interactions)
  }

  func test_load_matchesTheLeadsSchoolIgnoringCase() async {
    let model = makeModel(InboxFixtures.lead(school: "state UNIVERSITY"))
    await model.load()
    XCTAssertEqual(model.schoolId, "s1")
    XCTAssertEqual(model.coachesAtSchool.map(\.id), ["c1"])
    XCTAssertFalse(model.isLoading)
  }

  func test_load_leavesSchoolBlankWhenNothingMatches() async {
    let model = makeModel(InboxFixtures.lead(school: "Somewhere Else"))
    await model.load()
    XCTAssertEqual(model.schoolId, "")
    XCTAssertFalse(model.canConfirm)
  }

  func test_newCoachFieldsArePrefilledFromTheLead_splittingAtTheLastSpace() {
    let model = makeModel(InboxFixtures.lead(name: "Mary Jo Smith"))
    XCTAssertEqual(model.firstName, "Mary Jo")
    XCTAssertEqual(model.lastName, "Smith")
    XCTAssertEqual(model.email, "dana@state.edu")
    XCTAssertEqual(makeModel(InboxFixtures.lead(name: "Dana")).lastName, "")
  }

  func test_canConfirm_needsASchoolAndACoachOrANewCoachsNames() async {
    let model = makeModel()
    await model.load()
    XCTAssertFalse(model.canConfirm, "school matched but no coach chosen")
    model.selectExistingCoach("c1")
    XCTAssertTrue(model.canConfirm)

    model.startCreatingCoach()
    model.firstName = ""
    XCTAssertFalse(model.canConfirm, "creating a coach replaces the existing selection")
    model.firstName = "Dana"
    model.lastName = " "
    XCTAssertFalse(model.canConfirm, "a new coach needs both names")
    model.lastName = "Reyes"
    XCTAssertTrue(model.canConfirm)

    model.schoolId = ""
    XCTAssertFalse(model.canConfirm)
  }

  func test_changingSchoolClearsTheChosenCoach() async {
    let model = makeModel()
    await model.load()
    model.selectExistingCoach("c1")
    model.schoolId = "s2"
    XCTAssertEqual(model.selectedCoachId, "")
  }

  func test_confirm_existingCoach_logsAnInboundEmailThenResolvesTheLead() async throws {
    let model = makeModel(InboxFixtures.lead(id: "lead-1", type: .contact, note: "Hello"))
    await model.load()
    model.selectExistingCoach("c1")

    await model.confirm()

    XCTAssertTrue(model.didResolve)
    XCTAssertNil(model.submitError)
    XCTAssertTrue(interactions.coachRequests.isEmpty, "an existing coach is not recreated")
    let request = try XCTUnwrap(interactions.interactionRequests.first)
    XCTAssertEqual(request.type, "email")
    XCTAssertEqual(request.direction, "inbound")
    XCTAssertEqual(request.schoolId, "s1")
    XCTAssertEqual(request.coachId, "c1")
    XCTAssertEqual(request.content, "Hello")
    XCTAssertEqual(request.subject, "Contact via public profile")
    XCTAssertEqual(request.loggedBy, "u1")
    XCTAssertEqual(request.familyUnitId, "f1")
    XCTAssertEqual(inbox.resolved.map(\.leadId), ["lead-1"])
    XCTAssertEqual(inbox.resolved.first?.interactionId, "new-interaction-1")
    XCTAssertEqual(inbox.resolved.first?.familyUnitId, "f1")
  }

  func test_confirm_interestLead_logsAnInterestInteraction() async throws {
    let model = makeModel(InboxFixtures.lead(type: .interest))
    await model.load()
    model.selectExistingCoach("c1")

    await model.confirm()

    let request = try XCTUnwrap(interactions.interactionRequests.first)
    XCTAssertEqual(request.type, "interest")
    XCTAssertEqual(request.subject, "Interest via public profile")
  }

  func test_confirm_newCoach_createsTheCoachFirstAtTheChosenSchool() async throws {
    let model = makeModel(InboxFixtures.lead(name: "Dana Reyes"))
    await model.load()
    model.startCreatingCoach()
    model.role = .assistant

    await model.confirm()

    let coach = try XCTUnwrap(interactions.coachRequests.first)
    XCTAssertEqual(coach.schoolId, "s1")
    XCTAssertEqual(coach.firstName, "Dana")
    XCTAssertEqual(coach.lastName, "Reyes")
    XCTAssertEqual(coach.email, "dana@state.edu")
    XCTAssertEqual(coach.role, "assistant")
    XCTAssertEqual(coach.source, "Public profile lead")
    XCTAssertEqual(interactions.interactionRequests.first?.coachId, "new-coach-1")
    XCTAssertTrue(model.didResolve)
  }

  func test_confirm_interactionFailure_keepsTheLeadPendingAndRetryDoesNotAddASecondCoach() async {
    let model = makeModel()
    await model.load()
    model.startCreatingCoach()
    interactions.createInteractionError = InboxTestError()

    await model.confirm()

    XCTAssertFalse(model.didResolve)
    XCTAssertEqual(model.submitError, AssignCoachViewModel.failureMessage)
    XCTAssertTrue(inbox.resolved.isEmpty, "the lead is not resolved when the interaction was not logged")
    XCTAssertFalse(model.isSubmitting)

    interactions.createInteractionError = nil
    await model.confirm()

    XCTAssertEqual(interactions.coachRequests.count, 1, "retry reuses the coach the first attempt created")
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-1")
    XCTAssertTrue(model.didResolve)
    XCTAssertNil(model.submitError)
  }

  func test_confirm_resolveFailure_retryDoesNotLogASecondInteraction() async {
    let model = makeModel()
    await model.load()
    model.selectExistingCoach("c1")
    inbox.resolveError = InboxTestError()

    await model.confirm()

    XCTAssertFalse(model.didResolve)
    XCTAssertEqual(model.submitError, AssignCoachViewModel.failureMessage)
    XCTAssertEqual(interactions.interactionRequests.count, 1)

    inbox.resolveError = nil
    await model.confirm()

    XCTAssertEqual(interactions.interactionRequests.count, 1, "the interaction already logged is reused")
    XCTAssertEqual(inbox.resolved.count, 2)
    XCTAssertEqual(inbox.resolved.last?.interactionId, "new-interaction-1")
    XCTAssertTrue(model.didResolve)
  }

  func test_confirm_withoutAFamilyOrUser_writesNothing() async {
    let noFamily = makeModel(familyUnitId: nil)
    await noFamily.load()
    noFamily.selectExistingCoach("c1")
    await noFamily.confirm()
    XCTAssertTrue(interactions.interactionRequests.isEmpty)
    XCTAssertFalse(noFamily.didResolve)

    let noUser = makeModel(userId: nil)
    await noUser.load()
    noUser.selectExistingCoach("c1")
    await noUser.confirm()
    XCTAssertTrue(interactions.interactionRequests.isEmpty)
    XCTAssertTrue(inbox.resolved.isEmpty)
  }

  func test_confirm_whenNotConfirmable_doesNothing() async {
    let model = makeModel()
    await model.load()
    await model.confirm()
    XCTAssertTrue(interactions.interactionRequests.isEmpty)
    XCTAssertTrue(inbox.resolved.isEmpty)
  }

  func test_confirm_secondTapWhileTheFirstIsInFlight_writesOnce() async {
    let model = makeModel()
    await model.load()
    model.selectExistingCoach("c1")
    let gate = AsyncGate()
    inbox.resolveGate = gate

    let first = Task { await model.confirm() }
    let entered = await gate.untilEntered()
    XCTAssertTrue(entered)
    XCTAssertFalse(model.canConfirm, "no second submit while one is in flight")
    await model.confirm()
    gate.open()
    await first.value

    XCTAssertEqual(interactions.interactionRequests.count, 1)
    XCTAssertEqual(inbox.resolved.count, 1)
  }

  func test_retryAfterChangingSchoolAndCoach_logsForTheNewSelection() async throws {
    let model = makeModel()
    await model.load()
    model.selectExistingCoach("c1")
    inbox.resolveError = InboxTestError()
    await model.confirm()

    inbox.resolveError = nil
    model.schoolId = "s2"
    model.selectExistingCoach("c2")
    await model.confirm()

    let retried = try XCTUnwrap(interactions.interactionRequests.last)
    XCTAssertEqual(retried.schoolId, "s2", "the retried interaction must be for the new school")
    XCTAssertEqual(retried.coachId, "c2", "the retried interaction must be for the new coach")
    XCTAssertEqual(inbox.resolved.last?.interactionId, "new-interaction-2")
  }

  func test_retryAfterChangingSchool_doesNotReuseTheNewCoachCreatedForTheOldSchool() async throws {
    let model = makeModel()
    await model.load()
    model.startCreatingCoach()
    interactions.createInteractionError = InboxTestError()
    await model.confirm()

    interactions.createInteractionError = nil
    model.schoolId = "s2"
    model.startCreatingCoach()
    await model.confirm()

    XCTAssertEqual(interactions.coachRequests.map(\.schoolId), ["s1", "s2"])
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-2")
  }

  func test_retryAfterEditingTheNewCoach_createsTheEditedCoach() async throws {
    let model = makeModel()
    await model.load()
    model.startCreatingCoach()
    interactions.createInteractionError = InboxTestError()
    await model.confirm()

    interactions.createInteractionError = nil
    model.lastName = "Rivera"
    model.email = "new@state.edu"
    await model.confirm()

    XCTAssertEqual(interactions.coachRequests.count, 2)
    XCTAssertEqual(interactions.coachRequests.last?.lastName, "Rivera")
    XCTAssertEqual(interactions.coachRequests.last?.email, "new@state.edu")
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-2")
  }

  /// Fails the first attempt after the new coach was created, edits exactly one field, retries.
  private func retryAfterEditing(_ edit: (AssignCoachViewModel) -> Void) async -> AssignCoachViewModel {
    let model = makeModel()
    await model.load()
    model.startCreatingCoach()
    interactions.createInteractionError = InboxTestError()
    await model.confirm()
    XCTAssertEqual(interactions.coachRequests.count, 1, "the failed attempt had already created the coach")

    interactions.createInteractionError = nil
    edit(model)
    await model.confirm()
    return model
  }

  func test_retryAfterEditingOnlyTheFirstName_createsANewCoachWithIt() async {
    _ = await retryAfterEditing { $0.firstName = "Dani" }
    XCTAssertEqual(interactions.coachRequests.count, 2, "an edited first name is a different coach, not the cached one")
    XCTAssertEqual(interactions.coachRequests.last?.firstName, "Dani")
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-2")
  }

  func test_retryAfterEditingOnlyTheLastName_createsANewCoachWithIt() async {
    _ = await retryAfterEditing { $0.lastName = "Rivera" }
    XCTAssertEqual(interactions.coachRequests.count, 2, "an edited last name is a different coach, not the cached one")
    XCTAssertEqual(interactions.coachRequests.last?.lastName, "Rivera")
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-2")
  }

  func test_retryAfterEditingOnlyTheEmail_createsANewCoachWithIt() async {
    _ = await retryAfterEditing { $0.email = "other@state.edu" }
    XCTAssertEqual(interactions.coachRequests.count, 2, "an edited email is a different coach, not the cached one")
    XCTAssertEqual(interactions.coachRequests.last?.email, "other@state.edu")
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-2")
  }

  func test_retryAfterEditingOnlyTheRole_createsANewCoachWithIt() async {
    _ = await retryAfterEditing { $0.role = .assistant }
    XCTAssertEqual(interactions.coachRequests.count, 2, "an edited role is a different coach, not the cached one")
    XCTAssertEqual(interactions.coachRequests.last?.role, CoachRole.assistant.rawValue)
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-2")
  }

  func test_retryWithNothingEdited_reusesTheCoachItAlreadyCreated() async {
    _ = await retryAfterEditing { _ in }
    XCTAssertEqual(interactions.coachRequests.count, 1, "an unchanged retry never creates a second coach")
    XCTAssertEqual(interactions.interactionRequests.last?.coachId, "new-coach-1")
  }
}
