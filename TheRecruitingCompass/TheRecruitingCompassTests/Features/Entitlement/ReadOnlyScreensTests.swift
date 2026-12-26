import Supabase
import XCTest
@testable import TheRecruitingCompass

/// On a read-only plan, every way to add, edit or delete says so before anything is sent (ios#669).
@MainActor
final class ReadOnlyScreensTests: XCTestCase {
  nonisolated deinit {}

  private let schools = MockSchoolsService()
  private let coaches = MockCoachesService()
  private let interactions = MockInteractionsService()
  private let documents = MockDocumentsService()
  private let stats = MockPerformanceService()
  private let templates = MockCommunicationTemplatesService()
  private let drafts = MockInboundDraftsAPIService()
  private let videos = MockVideoLinksService()
  private let events = MockEventsService()
  private let inbox = StubInboxService()
  private let auth = MockAuthManager()
  private var families: FamilyManager!

  private typealias Action = (name: String, run: () async -> Void)

  override func setUp() async throws {
    auth.setMockUser(User(
      id: "user-1", email: "t@example.com", emailConfirmedAt: nil, createdAt: "2025-01-01T00:00:00Z",
      updatedAt: "2025-01-01T00:00:00Z", role: .player
    ))
    families = FamilyManager(familyService: MockFamilyService(), authManager: auth)
    families.currentMember = FamilyMember(
      id: "m1", userId: "user-1", familyUnitId: "fam-1", role: "athlete", addedAt: "2025-01-01T00:00:00Z", user: nil
    )
  }

  private func lock(_ gate: WriteGate) {
    gate.isReadOnly = { true }
    gate.role = { .parent }
  }

  /// Runs each action on its own, so one that forgets the notice can't hide behind the one before it.
  private func assertEachIsBlocked(_ gate: WriteGate, _ actions: [Action], line: UInt = #line) async {
    lock(gate)
    for action in actions {
      gate.isShowingNotice = false
      await action.run()
      XCTAssertTrue(gate.isShowingNotice, "\(action.name) must say the plan is read-only", line: line)
    }
  }

  private func schoolDetail() -> SchoolDetailViewModel {
    let vm = SchoolDetailViewModel(
      schoolId: "s1", schoolsService: schools, authManager: auth, familyManager: families, coachesService: coaches,
      preferenceService: MockPreferenceService(), cache: InMemoryCache()
    )
    vm.school = .mock(id: "s1", name: "State")
    return vm
  }

  private func coachDetail() async -> CoachDetailViewModel {
    coaches.stubbedCoaches = [.mock(id: "c1", firstName: "Jo", lastName: "Hale")]
    let vm = CoachDetailViewModel(
      coachId: "c1", allCoaches: coaches.stubbedCoaches, allSchools: [.mock(id: coaches.stubbedCoaches[0].schoolId, name: "State")],
      coachesService: coaches, interactionsService: interactions, authManager: auth, cache: InMemoryCache()
    )
    await vm.loadCoach()
    XCTAssertNotNil(vm.coach)
    return vm
  }

  func testSchoolDetail() async {
    let vm = schoolDetail()
    vm.newPro = "Close to home"
    vm.newCon = "Far away"
    vm.editedNotes = "Changed"
    vm.editedWhyProgram = "Changed"
    await assertEachIsBlocked(vm.writeGate, [
      ("status", { await vm.updateStatus(to: .contacted) }),
      ("favorite", { await vm.toggleFavorite() }),
      ("questionnaire", { await vm.setQuestionnaireCompleted(true) }),
      ("outreach notes", { await vm.saveOutreachNotes() }),
      ("notes", { await vm.saveNotes() }),
      ("add pro", { await vm.addPro() }),
      ("remove pro", { await vm.removePro(at: 0) }),
      ("add con", { await vm.addCon() }),
      ("remove con", { await vm.removeCon(at: 0) }),
      ("edit info", { vm.startEditingBasicInfo() }),
      ("edit philosophy", { vm.startEditingCoachingPhilosophy() }),
      ("academic data", { await vm.lookupAcademicData() }),
      ("college data", { await vm.lookupCollegeData() }),
      ("ask to delete", { vm.confirmDelete() }),
      ("delete", { await vm.deleteSchool() })
    ])
    XCTAssertEqual(vm.newPro, "Close to home", "what they typed stays")
    XCTAssertEqual(vm.editedNotes, "Changed", "what they typed stays")
    XCTAssertEqual(vm.school?.isFavorite, false)
    XCTAssertFalse(vm.isEditingAnything)
    XCTAssertFalse(vm.showDeleteConfirmation)
    let sent = [
      schools.updateStatusCallCount, schools.toggleFavoriteCallCount, schools.updateQuestionnaireCompletedCallCount,
      schools.updateNotesCallCount, schools.addProCallCount, schools.removeProCallCount, schools.addConCallCount,
      schools.removeConCallCount, schools.deleteSchoolCallCount, schools.cascadeDeleteSchoolCallCount
    ]
    XCTAssertEqual(sent, Array(repeating: 0, count: sent.count))
  }

  /// These save when the field loses focus, so tapping in and out must not bring up the notice.
  func testNotesLeftUnchanged_stayQuiet() async {
    let school = schoolDetail()
    lock(school.writeGate)
    await school.saveNotes()
    await school.saveOutreachNotes()
    XCTAssertFalse(school.writeGate.isShowingNotice)
    XCTAssertEqual(school.saveStatus, .idle)

    let coach = await coachDetail()
    lock(coach.writeGate)
    await coach.saveSharedNotes()
    XCTAssertFalse(coach.writeGate.isShowingNotice)
  }

  func testSchoolsList() async {
    let vm = SchoolsListViewModel(
      schoolsService: schools, familyManager: families, preferenceService: MockPreferenceService(), authManager: auth,
      cache: InMemoryCache()
    )
    let school = School.mock(id: "s1", name: "State")
    await assertEachIsBlocked(vm.writeGate, [
      ("favorite", { await vm.toggleFavorite(school: school) }),
      ("ask to delete", { vm.confirmDelete(school: school) }),
      ("delete", { vm.schoolToDelete = school; await vm.deleteSchool() })
    ])
    XCTAssertEqual(schools.toggleFavoriteCallCount + schools.deleteSchoolCallCount, 0)
  }

  func testAddForms_keepWhatWasTyped() async {
    let school = AddSchoolViewModel(schoolsService: schools, familyUnitId: "fam-1", userId: "user-1")
    school.formState.name = "State"
    await assertEachIsBlocked(school.writeGate, [
      ("save", { _ = await school.submitSchool() }), ("save anyway", { _ = await school.proceedDespiteDuplicate() })
    ])
    XCTAssertEqual(school.formState.name, "State")

    let coach = AddCoachViewModel(coachesService: coaches, familyUnitId: "fam-1", userId: "user-1")
    await assertEachIsBlocked(coach.writeGate, [("save", { _ = await coach.submitCoach() })])

    let contact = AddInteractionViewModel(interactionsService: interactions, familyUnitId: "fam-1", userId: "user-1")
    await assertEachIsBlocked(contact.writeGate, [("save", { _ = await contact.submitInteraction() })])

    XCTAssertEqual(schools.createSchoolCallCount + coaches.createCoachCallCount + interactions.createInteractionCallCount, 0)
  }

  func testCoachDetail() async {
    let vm = await coachDetail()
    vm.editedSharedNotes = "Changed"
    let interaction = Interaction.stub
    await assertEachIsBlocked(vm.writeGate, [
      ("tags", { await vm.saveTags(["priority"]) }),
      ("edit", { vm.startEditing() }),
      ("notes", { await vm.saveSharedNotes() }),
      ("direct message", { vm.armSocialDM(.twitter); await vm.confirmSocialDM() }),
      ("ask to delete interaction", { vm.confirmDeleteInteraction(interaction) }),
      ("delete interaction", { vm.interactionToDelete = interaction; await vm.deleteInteraction() }),
      ("ask to delete", { vm.confirmDelete() }),
      ("delete", { await vm.deleteCoach() })
    ])
    XCTAssertFalse(vm.isEditing)
    XCTAssertEqual(vm.editedSharedNotes, "Changed", "what they typed stays")
    XCTAssertEqual(coaches.updateCoachCallCount + coaches.deleteCoachCallCount, 0)
    XCTAssertEqual(interactions.createInteractionCallCount + interactions.deleteCallCount, 0)
  }

  func testInteractions() async {
    let list = InteractionsListViewModel(
      interactionsService: interactions, familyManager: families, authManager: auth, cache: InMemoryCache()
    )
    await assertEachIsBlocked(list.writeGate, [
      ("ask to delete", { list.confirmDelete(.stub) }),
      ("delete", { list.interactionToDelete = .stub; await list.deleteInteraction() })
    ])
    let detail = InteractionDetailViewModel(
      interactionId: "i1", familyUnitId: "fam-1", interactionsService: interactions, authManager: auth
    )
    await assertEachIsBlocked(detail.writeGate, [
      ("ask to delete", { detail.confirmDelete() }), ("delete", { _ = await detail.deleteInteraction() })
    ])
    XCTAssertEqual(interactions.deleteCallCount + interactions.cascadeDeleteCallCount, 0)
  }

  func testDocuments() async {
    let list = DocumentsListViewModel(
      documentsService: documents, schoolsService: schools, authManager: auth, familyManager: families,
      cache: InMemoryCache()
    )
    await assertEachIsBlocked(list.writeGate, [
      ("upload", { list.presentUploadForm() }), ("delete", { await list.deleteDocument(id: "d1") }),
      ("remove from school", { await list.unshareFromScope(id: "d1") })
    ])
    XCTAssertFalse(list.isUploadFormPresented)

    documents.stubbedDocument = .mock(id: "d1")
    let detail = DocumentDetailViewModel(
      documentId: "d1", documentsService: documents, schoolsService: schools, authManager: auth,
      familyManager: families, cache: InMemoryCache()
    )
    await detail.loadDocument()
    XCTAssertNotNil(detail.document)
    await assertEachIsBlocked(detail.writeGate, [
      ("edit", { detail.openEditForm() }), ("share", { detail.presentShareModal() }),
      ("restore", { await detail.restoreVersion() }),
      ("ask to delete", { detail.confirmDelete() }), ("delete", { await detail.deleteDocument() })
    ])
    XCTAssertFalse(detail.showEditSheet || detail.showShareModal || detail.showDeleteConfirmation)

    // Tapped inside the share sheet, so the reason goes there and not into a notice behind it.
    detail.writeGate.isShowingNotice = false
    await detail.removeShare(schoolId: "s1")
    XCTAssertEqual(detail.errorMessage, WriteGate.subscriptionMessage)
    XCTAssertFalse(detail.writeGate.isShowingNotice)
    XCTAssertEqual(documents.deleteDocumentCallCount + documents.revokeShareCallCount, 0)
    XCTAssertEqual(documents.updateDocumentIsCurrentCallCount, 0)
  }

  /// The file is stored before the document is saved, so an upload form left open as the plan ends must not send it.
  func testUploadFormOpenAsThePlanEnds_sendsNothingAndSaysWhyInTheForm() async {
    let vm = DocumentsListViewModel(
      documentsService: documents, schoolsService: schools, authManager: auth, familyManager: families,
      cache: InMemoryCache()
    )
    vm.presentUploadForm()
    vm.uploadTitle = "Transcript"
    lock(vm.writeGate)
    await vm.uploadDocument()
    XCTAssertEqual(vm.uploadError, WriteGate.subscriptionMessage)
    XCTAssertTrue(vm.isUploadFormPresented)
    XCTAssertEqual(vm.uploadTitle, "Transcript")
    XCTAssertEqual(documents.uploadDocumentCallCount, 0)
  }

  func testStatsAndVideos() async {
    let vm = PerformanceDashboardViewModel(
      performanceService: stats, familyManager: families, authManager: auth, cache: InMemoryCache()
    )
    let metric = stats.createTestMetric(id: "p1")
    await assertEachIsBlocked(vm.writeGate, [
      ("add", { vm.startAdding() }), ("edit", { vm.startEditing(metric) }),
      ("headline", { await vm.togglePrimary(metric) }), ("ask to delete", { vm.confirmDelete(metric) }),
      ("delete", { vm.metricToDelete = metric; await vm.deleteMetric() })
    ])
    XCTAssertFalse(vm.showAddForm || vm.showEditSheet || vm.showDeleteConfirmation)
    XCTAssertEqual(stats.setPrimaryMetricCallCount + stats.updateMetricCallCount + stats.deleteMetricCallCount, 0)

    let editor = VideoLinksEditorViewModel(
      service: videos, athleteUserId: "user-1", familyUnitId: "fam-1", isReadOnly: false
    )
    await assertEachIsBlocked(editor.writeGate, [("delete", { _ = await editor.deleteLink(id: "v1") })])
  }

  func testEventQuickLogCoachesAndStats() async {
    events.stubbedFetchedEvent = .mock(attended: false)
    let vm = EventDetailViewModel(
      eventsService: events, familyManager: families, authManager: auth, eventId: "test-event-id"
    )
    await vm.loadAll()
    vm.newMetricData.valueText = "90"
    await assertEachIsBlocked(vm.writeGate, [
      ("log", { vm.startQuickLog() }), ("add coach", { vm.selectedCoachId = "c9"; await vm.addCoach() }),
      ("remove coach", { await vm.removeCoach(id: "c1") }), ("open stat form", { vm.startAddMetric() }),
      ("add stat", { await vm.addMetric() }), ("delete stat", { await vm.deleteMetric(id: "p1") })
    ])
    XCTAssertFalse(vm.showQuickLogSheet || vm.showMetricForm)
    XCTAssertEqual(events.updateEventCallCount, 0)
  }

  func testTemplatesAndInboxes() async {
    let editor = CommunicationTemplatesViewModel(service: templates)
    await assertEachIsBlocked(editor.writeGate, [
      ("create", { editor.switchToCreateTab() }), ("save", { await editor.saveTemplate() }),
      ("ask to delete", { editor.confirmDelete(id: "t1") }), ("delete", { await editor.executeDelete() })
    ])
    XCTAssertEqual(editor.activeTab, .list)
    XCTAssertEqual(templates.createTemplateCallCount + templates.deleteTemplateCallCount, 0)

    let emails = InboundDraftsViewModel(apiService: drafts, authManager: auth)
    let draft = InboundEmailDraft(
      id: "d1", familyUnitId: "fam-1", rawEmailId: nil, matchedCoachId: nil, matchedSchoolId: nil, senderName: nil,
      senderEmail: "coach@school.edu", subject: nil, bodyText: nil, occurredAt: "2026-09-01T00:00:00Z",
      status: "pending", confirmedInteractionId: nil, createdAt: "2026-09-01T00:00:00Z"
    )
    emails.drafts = [draft]
    await assertEachIsBlocked(emails.writeGate, [
      ("review", { emails.reviewDraft(draft) })
    ])
    XCTAssertNil(emails.draftToReview)
    // The server allows discarding on a read-only plan, and so does web.
    await emails.discard(draft)
    XCTAssertEqual(drafts.discardCallCount, 1)

    let leads = ProfileInboxViewModel(service: inbox)
    await assertEachIsBlocked(leads.writeGate, [
      ("dismiss", { await leads.dismiss(InboxFixtures.lead(id: "p", status: .pending)) })
    ])
    XCTAssertTrue(inbox.dismissed.isEmpty)
  }

  /// Favorites are changed inside a sheet, which would hide the notice; deleting a search stays allowed.
  func testSavedSearches() async {
    let vm = SavedSearchesViewModel(list: .schools, repository: MockSavedSearchesRepository())
    lock(vm.writeGate)
    let search = SavedSearch(
      id: "x", userId: "user-1", familyUnitId: "fam-1", name: "D3", description: nil, query: "d3", searchType: .schools,
      filters: SavedSearchFilters()
    )
    await vm.toggleFavorite(search)
    XCTAssertEqual(vm.actionError, WriteGate.subscriptionMessage)
    XCTAssertFalse(vm.writeGate.isShowingNotice)
    await vm.delete(search)
    XCTAssertNotEqual(vm.actionError, WriteGate.subscriptionMessage)
  }

  /// A save made inside a sheet is sent, so the server's refusal has to be explained there with the form still open.
  func testRefusedSaveInASheet_explainsAndKeepsTheFormOpen() async {
    let vm = schoolDetail()
    vm.startEditingBasicInfo()
    schools.shouldThrowError = true
    schools.shouldSucceed = false
    schools.errorToThrow = PostgrestError(code: "PGRST116", message: "0 rows")
    vm.writeGate.cannotWrite = { true }
    vm.writeGate.role = { .parent }
    await vm.saveBasicInfo()
    XCTAssertEqual(vm.errorMessage, WriteGate.subscriptionMessage)
    XCTAssertTrue(vm.isEditingBasicInfo)
    XCTAssertFalse(vm.isShowingErrorAlert, "the sheet shows it; an alert behind the sheet can't")
  }

  /// The app doesn't know yet that the plan ended, so the delete is sent. The fallback delete must not replace the
  /// refusal with an error of its own, or nothing would say why.
  func testRefusedDelete_keepsItsReasonAndSkipsTheFallback() async {
    schools.simpleDeleteShouldFail = true
    schools.errorToThrow = NothingChangedError()
    let list = SchoolsListViewModel(
      schoolsService: schools, familyManager: families, preferenceService: MockPreferenceService(), authManager: auth,
      cache: InMemoryCache()
    )
    let detail = schoolDetail()
    for gate in [list.writeGate, detail.writeGate] {
      gate.cannotWrite = { true }
      gate.role = { .parent }
    }
    list.confirmDelete(school: .mock(id: "s1", name: "State"))
    await list.deleteSchool()
    XCTAssertEqual(list.deleteErrorMessage, WriteGate.subscriptionMessage)
    let deleted = await detail.deleteSchool()
    XCTAssertFalse(deleted)
    XCTAssertEqual(detail.deleteErrorMessage, WriteGate.subscriptionMessage)
    XCTAssertEqual(schools.deleteSchoolCallCount, 2)
    XCTAssertEqual(schools.cascadeDeleteSchoolCallCount, 0)
  }

  func testRefusalsFromOurOwnAPI_areRecognised() {
    XCTAssertTrue(isWriteRefused(SchoolEnrichmentError.server(402)))
    XCTAssertTrue(isWriteRefused(InboundDraftsAPIError.server(402)))
    XCTAssertTrue(isWriteRefused(SchoolRecommendationError.serverError(402)))
    XCTAssertFalse(isWriteRefused(SchoolEnrichmentError.server(500)))
    XCTAssertFalse(isWriteRefused(InboundDraftsAPIError.server(500)))
    XCTAssertFalse(isWriteRefused(SchoolRecommendationError.serverError(429)))
  }
}

private extension Interaction {
  static let stub = Interaction(
    id: "i1", type: .email, direction: .outbound, schoolId: "s1", coachId: "c1", subject: "Hi", content: nil,
    sentiment: nil, occurredAt: "2026-02-08T10:00:00Z", loggedBy: "user-1", attachments: nil, familyUnitId: "fam-1",
    createdAt: "2026-02-08T10:00:00Z", updatedAt: nil
  )
}
