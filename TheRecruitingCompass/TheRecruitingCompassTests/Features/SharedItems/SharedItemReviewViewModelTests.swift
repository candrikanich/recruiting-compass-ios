import XCTest
@testable import TheRecruitingCompass

private struct WrongStep: Error, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }
}

@MainActor
final class SharedItemReviewViewModelTests: XCTestCase {
  private var directory: URL!
  private var store: SharedItemStore!
  private var inbox: SharedItemsInbox!
  private var auth: MockAuthManager!
  private var family: MockFamilyService!
  private var familyManager: FamilyManager!
  private var videoLinks: MockVideoLinksService!
  private var documents: MockDocumentsService!
  private var schools: MockSchoolsService!
  private var plans: MockEntitlementService!
  private var events: MockEventsService!

  nonisolated deinit {}

  override func setUp() async throws {
    directory = FileManager.default.temporaryDirectory.appending(path: "SharedItemReviewTests-\(UUID().uuidString)")
    store = SharedItemStore(directory: directory)
    inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "parent-1")
    auth = MockAuthManager()
    family = MockFamilyService()
    familyManager = FamilyManager(familyService: family, authManager: auth)
    videoLinks = MockVideoLinksService()
    documents = MockDocumentsService()
    schools = MockSchoolsService()
    plans = MockEntitlementService()
    events = MockEventsService()
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: directory)
  }

  // MARK: Setup

  private func signIn(_ id: String, _ role: UserRole) {
    auth.setMockUser(User(
      id: id, email: "\(id)@example.com", emailConfirmedAt: nil, createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z", role: role))
  }

  private func member(_ userId: String, family: String, role: String, name: String? = nil) -> FamilyMember {
    FamilyMember(
      id: "\(family)-\(userId)", userId: userId, familyUnitId: family, role: role, addedAt: nil,
      user: name.map { FamilyMemberUser(id: userId, email: "\(userId)@example.com", fullName: $0, role: role) })
  }

  /// A parent whose current family is "home"; `away` adds a second family.
  private func signInParent(home: [FamilyMember], away: [FamilyMember]? = nil) async {
    signIn("parent-1", .parent)
    let homeParent = member("parent-1", family: "home", role: "parent")
    family.stubbedMemberships = [homeParent]
    family.familyPlayersStub = [FamilyPlayer(familyUnitId: "home", graduationYear: 2027)]
    family.membersByFamilyUnitId["home"] = [homeParent] + home
    if let away {
      let awayParent = member("parent-1", family: "away", role: "parent")
      family.stubbedMemberships?.append(awayParent)
      family.membersByFamilyUnitId["away"] = [awayParent] + away
    }
    await familyManager.loadFamilyData()
  }

  private func signInParentOfMaya() async {
    await signInParent(home: [member("maya", family: "home", role: "player", name: "Maya Lee")])
  }

  private func signInParentOfTwoFamilies() async {
    await signInParent(
      home: [member("maya", family: "home", role: "player", name: "Maya Lee")],
      away: [member("alex", family: "away", role: "player", name: "Alex Lee")])
  }

  private func shareVideo(_ url: String = "https://www.hudl.com/video/3/1/2") throws -> SharedItem {
    let item = try store.add(kind: .video, title: "Junior highlights", url: URL(string: url))
    inbox.reload()
    return item
  }

  private func sharePDF() throws -> SharedItem {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)-transcript.pdf")
    try Data("%PDF".utf8).write(to: file)
    addTeardownBlock { try? FileManager.default.removeItem(at: file) }
    let item = try store.add(kind: .document, title: "Fall transcript", file: file)
    inbox.reload()
    return item
  }

  private func review(_ item: SharedItem) -> SharedItemReviewViewModel {
    SharedItemReviewViewModel(
      item: item, inbox: inbox, familyManager: familyManager, authManager: auth,
      videoLinksService: videoLinks, documentsService: documents, schoolsService: schools,
      eventsService: events,
      entitlementService: plans)
  }

  private func videoForm(_ review: SharedItemReviewViewModel) throws -> (VideoLinksEditorViewModel, VideoLinkDraft) {
    guard case .video(let editor, let draft) = review.step else {
      throw WrongStep("expected the video form, got \(review.step)")
    }
    return (editor, draft)
  }

  private func documentForm(_ review: SharedItemReviewViewModel) throws -> DocumentsListViewModel {
    guard case .document(let form) = review.step else {
      throw WrongStep("expected the document form, got \(review.step)")
    }
    return form
  }

  private func shareEvent(text: String = "Winter Camp\nDate: January 23, 2100") throws -> SharedItem {
    let item = try store.add(
      kind: .event, title: "Camps", url: URL(string: "https://example.com/camp"),
      page: SharedPage(title: "Camps", headings: ["Winter Camp"], text: text))
    inbox.reload()
    return item
  }

  private func eventForm(_ review: SharedItemReviewViewModel) throws -> CreateEventViewModel {
    guard case .event(let form) = review.step else {
      throw WrongStep("expected the event form, got \(review.step)")
    }
    return form
  }

  private func athleteChoices(_ review: SharedItemReviewViewModel) throws -> [AthleteRecipient] {
    guard case .chooseAthlete(let athletes) = review.step else {
      throw WrongStep("expected a choice of athlete, got \(review.step)")
    }
    return athletes
  }

  // MARK: Who it is for

  func test_player_savesToTheirOwnProfile() async throws {
    signIn("maya", .player)
    let me = member("maya", family: "home", role: "player", name: "Maya Lee")
    family.stubbedMemberships = [me]
    family.membersByFamilyUnitId["home"] = [me, member("sibling", family: "home", role: "player", name: "Sam Lee")]
    await familyManager.loadFamilyData()
    inbox.userChanged(to: "maya")

    let review = try review(shareVideo())
    await review.start()

    let (editor, draft) = try videoForm(review)
    XCTAssertNil(review.athleteName)
    let saved = await editor.addLink(platform: draft.platform, url: draft.url, title: draft.title)
    XCTAssertTrue(saved)
    XCTAssertEqual(videoLinks.links.map(\.userId), ["maya"])
  }

  func test_parentOfOneAthlete_savesToTheAthletesProfile() async throws {
    await signInParentOfMaya()
    let review = try review(shareVideo())
    await review.start()

    let (editor, draft) = try videoForm(review)
    XCTAssertEqual(review.athleteName, "Maya Lee")
    let saved = await editor.addLink(platform: draft.platform, url: draft.url, title: draft.title)
    XCTAssertTrue(saved)
    XCTAssertEqual(videoLinks.links.map(\.userId), ["maya"])
    XCTAssertEqual(videoLinks.links.map(\.familyUnitId), ["home"])
  }

  func test_parentWithAthletesInTwoFamilies_isAsked_andSavesToTheOneTheyPick() async throws {
    await signInParentOfTwoFamilies()
    let review = try review(shareVideo())
    await review.start()

    let athletes = try athleteChoices(review)
    XCTAssertEqual(Set(athletes.map(\.name)), ["Maya Lee", "Alex Lee"])
    XCTAssertTrue(athletes.allSatisfy { $0.familyLabel != nil })
    await review.choose(try XCTUnwrap(athletes.first { $0.userId == "alex" }))

    let (editor, draft) = try videoForm(review)
    let saved = await editor.addLink(platform: draft.platform, url: draft.url, title: draft.title)
    XCTAssertTrue(saved)
    XCTAssertEqual(videoLinks.links.map(\.userId), ["alex"])
    XCTAssertEqual(videoLinks.links.map(\.familyUnitId), ["away"])
    XCTAssertEqual(familyManager.familyUnitId, "home", "reviewing must not switch the app's family")
  }

  func test_parentWithTwoAthletesInOneFamily_isAsked() async throws {
    await signInParent(home: [
      member("maya", family: "home", role: "player", name: "Maya Lee"),
      member("sam", family: "home", role: "player", name: "Sam Lee")
    ])
    let review = try review(shareVideo())
    await review.start()
    XCTAssertEqual(try athleteChoices(review).map(\.userId), ["maya", "sam"])
  }

  func test_otherFamilyCannotBeRead_saysSo_insteadOfPickingTheOnlyAthleteItKnows() async throws {
    await signInParentOfTwoFamilies()
    family.familyUnitIdsToFail = ["away"]
    let review = try review(shareVideo())
    await review.start()
    guard case .failed = review.step else { return XCTFail("got \(review.step)") }

    family.familyUnitIdsToFail = []
    await review.start()
    XCTAssertEqual(try athleteChoices(review).count, 2)
  }

  func test_parentWithNoAthleteYet_isTold() async throws {
    await signInParent(home: [])
    let review = try review(shareVideo())
    await review.start()
    guard case .noAthlete = review.step else { return XCTFail("got \(review.step)") }
  }

  // MARK: The plan of the family being saved to

  private func plan(_ family: String, _ status: SubscriptionStatus) -> FamilySubscription {
    FamilySubscription(familyUnitId: family, status: status, source: "test", trialEndsAt: nil, currentPeriodEnd: nil)
  }

  func test_otherFamilyOnAReadOnlyPlan_isExplained_insteadOfOpeningAFormThatCannotSave() async throws {
    await signInParentOfTwoFamilies()
    plans.subscriptionsByFamilyId = ["away": plan("away", .readOnly)]
    for item in [try shareVideo(), try sharePDF()] {
      let review = review(item)
      await review.start()
      await review.choose(try XCTUnwrap(athleteChoices(review).first { $0.userId == "alex" }))
      guard case .readOnlyPlan(athleteName: "Alex Lee") = review.step else { return XCTFail("got \(review.step)") }
    }
    XCTAssertEqual(inbox.items.count, 2)
  }

  func test_otherFamilyOnAPaidPlan_opensTheForm_judgedByThatPlan() async throws {
    await signInParentOfTwoFamilies()
    plans.subscriptionsByFamilyId = ["home": plan("home", .readOnly), "away": plan("away", .active)]
    let review = try review(shareVideo())
    await review.start()
    await review.choose(try XCTUnwrap(athleteChoices(review).first { $0.userId == "alex" }))
    _ = try videoForm(review)
    XCTAssertEqual(review.otherFamilyPlan?.canWrite, true)
  }

  func test_familyTheAppIsShowing_usesTheAppsOwnPlan() async throws {
    await signInParentOfMaya()
    let review = try review(shareVideo())
    await review.start()
    XCTAssertNil(review.otherFamilyPlan)
    XCTAssertEqual(plans.requestedFamilyIds, [])
  }

  func test_twoQuickTaps_openTheFormForTheLastOneOnly() async throws {
    await signInParent(home: [
      member("maya", family: "home", role: "player", name: "Maya Lee"),
      member("sam", family: "home", role: "player", name: "Sam Lee")
    ])
    let review = try review(shareVideo())
    await review.start()
    let athletes = try athleteChoices(review)
    let gate = AsyncGate()
    videoLinks.fetchGate = gate
    let first = Task { await review.choose(athletes[0]) }
    while await gate.enteredCount == 0 { await Task.yield() }
    videoLinks.fetchGate = nil
    await review.choose(athletes[1])
    await gate.open()
    await first.value

    let (editor, draft) = try videoForm(review)
    XCTAssertEqual(review.athleteName, "Sam Lee")
    let saved = await editor.addLink(platform: draft.platform, url: draft.url, title: draft.title)
    XCTAssertTrue(saved)
    XCTAssertEqual(videoLinks.links.map(\.userId), ["sam"])
  }

  // MARK: Video links

  func test_videoForm_isFilledIn_andSavesNothingByItself() async throws {
    await signInParentOfMaya()
    let item = try shareVideo()
    let review = review(item)
    await review.start()
    let (_, draft) = try videoForm(review)
    XCTAssertEqual(
      draft, VideoLinkDraft(platform: .hudl, url: "https://www.hudl.com/video/3/1/2", title: "Junior highlights"))
    XCTAssertEqual(videoLinks.links, [])
    XCTAssertEqual(inbox.items, [item])
  }

  func test_existingLinksCannotLoad_offersNoForm_andRetryKeepsTheChosenAthlete() async throws {
    await signInParentOfTwoFamilies()
    videoLinks.fetchError = URLError(.notConnectedToInternet)
    let review = try review(shareVideo())
    await review.start()
    await review.choose(try XCTUnwrap(athleteChoices(review).first { $0.userId == "alex" }))
    guard case .failed = review.step else { return XCTFail("got \(review.step)") }

    videoLinks.fetchError = nil
    await review.start()
    _ = try videoForm(review)
    XCTAssertEqual(review.athleteName, "Alex Lee")
  }

  func test_fullProfile_isExplainedBeforeTheForm() async throws {
    await signInParentOfMaya()
    videoLinks.links = (0..<5).map { index in
      VideoLink(
        id: "\(index)", userId: "maya", familyUnitId: "home", platform: .hudl, url: "https://hudl.com/\(index)",
        title: nil, position: index, healthStatus: .unknown, lastHealthCheck: nil, createdAt: nil, updatedAt: nil)
    }
    let review = try review(shareVideo())
    await review.start()
    guard case .videoLinksFull(limit: 5) = review.step else { return XCTFail("got \(review.step)") }
  }

  func test_saved_removesTheItem() async throws {
    await signInParentOfMaya()
    let review = try review(shareVideo())
    review.saved()
    XCTAssertEqual(store.items(), [])
    XCTAssertEqual(inbox.items, [])
  }

  func test_platform_comesFromTheHost() {
    let expected: [String?: VideoLinkPlatform] = [
      "www.hudl.com": .hudl, "youtu.be": .youtube, "m.youtube.com": .youtube, "WWW.YouTube.com": .youtube,
      "vimeo.com": .vimeo, "player.vimeo.com": .vimeo, "nothudl.com": .other, "hudl.com.example.org": .other, nil: .other
    ]
    for (host, platform) in expected {
      XCTAssertEqual(VideoLinkPlatform(host: host), platform, host ?? "no host")
    }
  }

  // MARK: Documents

  func test_pdf_uploadsForThePickedAthlete_thenLeavesTheList() async throws {
    await signInParentOfTwoFamilies()
    let review = try review(sharePDF())
    await review.start()
    await review.choose(try XCTUnwrap(athleteChoices(review).first { $0.userId == "alex" }))

    let form = try documentForm(review)
    XCTAssertEqual(form.uploadTitle, "Fall transcript")
    XCTAssertEqual(documents.uploadDocumentCallCount, 0)
    form.uploadType = .transcript
    await form.uploadDocument()

    XCTAssertEqual(documents.lastUploadDocumentUserId, "alex")
    XCTAssertEqual(documents.lastUploadDocumentFamilyUnitId, "away")
    XCTAssertEqual(documents.lastUploadDocumentUploadedBy, "parent-1")
    XCTAssertFalse(form.isUploadFormPresented)
    XCTAssertEqual(inbox.items, [])
  }

  func test_pdf_failedUpload_keepsTheItem() async throws {
    await signInParentOfMaya()
    documents.shouldThrowUploadDocument = true
    let item = try sharePDF()
    let review = review(item)
    await review.start()
    let form = try documentForm(review)
    form.uploadType = .transcript
    await form.uploadDocument()
    XCTAssertNotNil(form.uploadError)
    XCTAssertEqual(inbox.items, [item])
  }

  func test_pdf_cancel_keepsTheItem() async throws {
    await signInParentOfMaya()
    let item = try sharePDF()
    let review = review(item)
    await review.start()
    try documentForm(review).dismissUploadForm()
    XCTAssertEqual(inbox.items, [item])
    XCTAssertEqual(documents.uploadDocumentCallCount, 0)
  }

  func test_pdf_cannotBeCancelledMidUpload_butTheOrdinaryFormStillCan() async throws {
    await signInParentOfMaya()
    let review = try review(sharePDF())
    await review.start()
    let form = try documentForm(review)
    XCTAssertTrue(form.canCancelUpload)
    form.isUploading = true
    XCTAssertFalse(form.canCancelUpload)

    let ordinary = DocumentsListViewModel(
      documentsService: documents, schoolsService: schools, authManager: auth, familyManager: familyManager)
    ordinary.isUploading = true
    XCTAssertTrue(ordinary.canCancelUpload)
  }

  func test_pdf_closedReview_isReleased() async throws {
    await signInParentOfMaya()
    weak var released: SharedItemReviewViewModel?
    let item = try sharePDF()
    do {
      let review = review(item)
      await review.start()
      _ = try documentForm(review)
      released = review
    }
    XCTAssertNil(released)
  }

  func test_pdf_offersOnlyTypesThatAcceptAPDF_andChoosesNone() async throws {
    await signInParentOfMaya()
    let review = try review(sharePDF())
    await review.start()
    let form = try documentForm(review)
    XCTAssertNil(form.uploadType)
    XCTAssertEqual(form.uploadTypeChoices, [.transcript, .resume, .recLetter, .questionnaire])
  }

  func test_pdf_fileGone_isExplained() async throws {
    await signInParentOfMaya()
    let item = try sharePDF()
    try FileManager.default.removeItem(at: XCTUnwrap(store.fileURL(for: item)))
    let review = review(item)
    await review.start()
    guard case .fileMissing = review.step else { return XCTFail("got \(review.step)") }
  }

  func test_ordinaryUploadForm_stillOffersEveryType() {
    let form = DocumentsListViewModel(
      documentsService: documents, schoolsService: schools, authManager: auth, familyManager: familyManager)
    form.presentUploadForm()
    XCTAssertFalse(form.hasFixedFile)
    XCTAssertEqual(form.uploadTypeChoices, DocumentType.uploadableCases)
  }
}

// MARK: Events

extension SharedItemReviewViewModelTests {
  func test_event_opensFilledInAndCreatesNothingByItself() async throws {
    await signInParentOfMaya()
    let review = try review(shareEvent())
    await review.start()
    let form = try eventForm(review)
    XCTAssertEqual(form.formData.name, "Winter Camp")
    XCTAssertEqual(form.formData.type, .camp)
    XCTAssertEqual(form.formData.url, "https://example.com/camp")
    XCTAssertNotNil(form.formData.startDate)
    XCTAssertEqual(review.athleteName, "Maya Lee")
    XCTAssertEqual(events.createEventCallCount, 0)
    XCTAssertEqual(inbox.items.count, 1)
  }

  func test_eventForAnotherFamily_isSavedToThatFamilyUnderTheUsersOwnId() async throws {
    await signInParentOfTwoFamilies()
    let review = try review(shareEvent())
    await review.start()
    let alex = try XCTUnwrap(athleteChoices(review).first { $0.userId == "alex" })
    await review.choose(alex)
    _ = await (try eventForm(review)).createEvent()
    XCTAssertEqual(events.lastCreateEventRequest?.familyUnitId, "away")
    XCTAssertEqual(events.lastCreateEventRequest?.userId, "parent-1")
    XCTAssertEqual(familyManager.familyUnitId, "home")
  }

  func test_eventWithNoDate_cannotBeCreatedUntilOneIsChosen() async throws {
    await signInParentOfMaya()
    let review = try review(shareEvent(text: "Winter Camp"))
    await review.start()
    let form = try eventForm(review)
    XCTAssertNil(form.formData.startDate)
    XCTAssertTrue(form.isSubmitDisabled)
    let id = await form.createEvent()
    XCTAssertNil(id)
    XCTAssertEqual(events.createEventCallCount, 0)
  }

  func test_parentWithNoAthleteYet_canStillReviewAnEvent() async throws {
    await signInParent(home: [])
    let review = try review(shareEvent())
    await review.start()
    XCTAssertNotNil(try eventForm(review).formData.startDate)
    XCTAssertNil(review.athleteName)
  }
}
