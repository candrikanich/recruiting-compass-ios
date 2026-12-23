import SwiftUI
import XCTest
@testable import TheRecruitingCompass

/// What keeps a shared item from reaching the wrong family or being saved twice, for a parent whose app shows Maya's
/// family ("home") while Alex is in another one ("away").
@MainActor
final class SharedItemReviewGuardTests: XCTestCase {
  private let auth = MockAuthManager()
  private let family = MockFamilyService()
  private let videoLinks = MockVideoLinksService()
  private let documents = MockDocumentsService()
  private let schools = MockSchoolsService()
  private let plans = MockEntitlementService()
  private var directory: URL!
  private var store: SharedItemStore!
  private var inbox: SharedItemsInbox!
  private var familyManager: FamilyManager!
  private var window: UIWindow?

  nonisolated deinit {}

  override func setUp() async throws {
    directory = FileManager.default.temporaryDirectory.appending(path: "SharedItemReviewGuardTests-\(UUID().uuidString)")
    store = SharedItemStore(directory: directory)
    inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "parent-1")
    auth.setMockUser(User(
      id: "parent-1", email: "parent@example.com", emailConfirmedAt: nil, createdAt: "2024-01-01T00:00:00Z",
      updatedAt: "2024-01-01T00:00:00Z", role: .parent))
    let parents = ["home", "away"].map { member("parent-1", family: $0, role: "parent", name: "Jordan Lee") }
    family.stubbedMemberships = parents
    family.familyPlayersStub = [FamilyPlayer(familyUnitId: "home", graduationYear: 2027)]
    family.membersByFamilyUnitId = [
      "home": [parents[0], member("maya", family: "home", role: "player", name: "Maya Lee")],
      "away": [parents[1], member("alex", family: "away", role: "player", name: "Alex Lee")]
    ]
    familyManager = FamilyManager(familyService: family, authManager: auth)
    await familyManager.loadFamilyData()
  }

  override func tearDown() async throws {
    window?.isHidden = true
    window = nil
    try? FileManager.default.removeItem(at: directory)
  }

  private func member(_ userId: String, family: String, role: String, name: String) -> FamilyMember {
    FamilyMember(
      id: "\(family)-\(userId)", userId: userId, familyUnitId: family, role: role, addedAt: nil,
      user: FamilyMemberUser(id: userId, email: "\(userId)@example.com", fullName: name, role: role))
  }

  private func plan(_ family: String, _ status: SubscriptionStatus) -> FamilySubscription {
    FamilySubscription(familyUnitId: family, status: status, source: "test", trialEndsAt: nil, currentPeriodEnd: nil)
  }

  private func recipient(_ userId: String) async throws -> AthleteRecipient {
    let recipients = try await familyManager.athleteRecipients()
    return try XCTUnwrap(recipients.first { $0.userId == userId })
  }

  private func reviewPDF() throws -> SharedItemReviewViewModel {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)-transcript.pdf")
    try Data("%PDF".utf8).write(to: file)
    addTeardownBlock { try? FileManager.default.removeItem(at: file) }
    return review(try store.add(kind: .document, title: "Fall transcript", file: file))
  }

  private func review(_ item: SharedItem) -> SharedItemReviewViewModel {
    SharedItemReviewViewModel(
      item: item, inbox: inbox, familyManager: familyManager, authManager: auth, videoLinksService: videoLinks,
      documentsService: documents, schoolsService: schools, entitlementService: plans)
  }

  private func show(_ review: SharedItemReviewViewModel, appPlan: EntitlementStore) {
    let window = UIWindow(frame: UIScreen.main.bounds)
    window.rootViewController = UIHostingController(
      rootView: SharedItemReviewSheet(viewModel: review).environment(appPlan).environment(AuthManager.shared))
    window.makeKeyAndVisible()
    self.window = window
  }

  func test_pdf_offersTheSchoolsOfTheFamilyItIsSavedTo() async throws {
    try await reviewPDF().choose(recipient("alex"))
    XCTAssertEqual(schools.lastFetchSchoolsFamilyUnitId, "away")
  }

  func test_pdf_twoQuickTaps_openTheFormForTheLastOneOnly() async throws {
    let review = try reviewPDF()
    let (alex, maya) = (try await recipient("alex"), try await recipient("maya"))
    let gate = AsyncGate()
    plans.fetchGateByFamily = { _ in await gate.wait() }
    let first = Task { await review.choose(alex) }
    let isWaiting = await gate.untilEntered()
    XCTAssertTrue(isWaiting)
    await review.choose(maya)
    gate.open()
    await first.value

    guard case .document(let form) = review.step else { return XCTFail("got \(review.step)") }
    XCTAssertEqual(review.athleteName, "Maya Lee")
    form.uploadType = .transcript
    await form.uploadDocument()
    XCTAssertEqual(documents.lastUploadDocumentUserId, "maya")
    XCTAssertEqual(documents.lastUploadDocumentFamilyUnitId, "home")
  }

  func test_upload_refreshesTheDocumentsOfTheFamilyItWasSavedTo() async throws {
    let cache = InMemoryCache()
    for family in ["home", "away"] {
      await cache.set(["cached"], forKey: ListCacheKeys.documents(familyUnitId: family), ttlSeconds: 60)
    }
    let form = DocumentsListViewModel(
      documentsService: documents, schoolsService: schools, authManager: auth, familyManager: familyManager, cache: cache,
      recipient: try await recipient("alex"))
    let file = directory.appending(path: "transcript.pdf")
    try Data("%PDF".utf8).write(to: file)
    form.presentUploadForm(title: "Fall transcript", file: file)
    form.uploadType = .transcript
    await form.uploadDocument()

    let away = await cache.get([String].self, forKey: ListCacheKeys.documents(familyUnitId: "away"))
    let home = await cache.get([String].self, forKey: ListCacheKeys.documents(familyUnitId: "home"))
    XCTAssertNil(away)
    XCTAssertEqual(home, ["cached"])
  }

  func test_savedItemThatCannotBeDeleted_saysItWasSaved() throws {
    let item = try store.add(kind: .video, title: "Junior highlights", url: URL(string: "https://youtu.be/example"))
    let folder = directory.appending(path: "SharedItems/\(item.id.uuidString)").path
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }

    review(item).saved()

    XCTAssertEqual(inbox.items, [item])
    XCTAssertEqual(inbox.errorText, "It was saved, but it's still in this list. Discard it here.")
  }

  func test_savedItemOnlyPartlyDeleted_isNotSaidToBeInTheList() throws {
    let item = try store.add(kind: .video, title: "Junior highlights", url: URL(string: "https://youtu.be/example"))
    let folder = directory.appending(path: "SharedItems").path
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }

    review(item).saved()

    XCTAssertEqual(inbox.items, [])
    XCTAssertNil(inbox.errorText)
  }

  func test_accountChangingWhileAthletesLoad_offersNobody() async throws {
    let gate = AsyncGate()
    family.fetchFamilyMembersGate = { _ in await gate.wait() }
    let load = Task { try await familyManager.athleteRecipients() }
    let isWaiting = await gate.untilEntered()
    XCTAssertTrue(isWaiting)
    familyManager.reset()
    gate.open()
    do {
      let recipients = try await load.value
      XCTFail("offered \(recipients.map(\.name)) from the previous account")
    } catch is CancellationError {}
  }

  /// The app's own family is read-only here; Alex's is not, so the form must not be blocked.
  func test_form_isJudgedByThePlanOfTheFamilyItIsSavedTo() async throws {
    plans.subscriptionsByFamilyId = ["home": plan("home", .readOnly), "away": plan("away", .active)]
    let appPlan = EntitlementStore(service: plans)
    await appPlan.load(familyUnitId: "home")
    XCTAssertTrue(appPlan.isReadOnly)
    let review = review(try store.add(kind: .video, title: "Highlights", url: URL(string: "https://youtu.be/example")))
    await review.choose(try await recipient("alex"))

    show(review, appPlan: appPlan)

    for _ in 0..<100 {
      if case .video(let editor, _) = review.step, let cannotWrite = editor.writeGate.cannotWrite {
        XCTAssertFalse(cannotWrite())
        XCTAssertFalse(editor.writeGate.isReadOnly())
        return
      }
      try await Task.sleep(for: .milliseconds(50))
    }
    XCTFail("the form never read a plan")
  }

  /// The file is stored before the document is saved, so a read-only family has to be stopped before the upload.
  func test_pdfForm_readOnlyFamily_saysSoAndUploadsNothing() async throws {
    plans.subscriptionsByFamilyId = ["home": plan("home", .readOnly)]
    let appPlan = EntitlementStore(service: plans)
    await appPlan.load(familyUnitId: "home")
    let review = try reviewPDF()
    show(review, appPlan: appPlan)

    // The sheet loads the athletes itself as it opens, which would replace a form chosen any earlier.
    var isOffered = false
    for _ in 0..<100 where !isOffered {
      if case .chooseAthlete = review.step { isOffered = true } else { try await Task.sleep(for: .milliseconds(50)) }
    }
    XCTAssertTrue(isOffered, "got \(review.step)")
    await review.choose(try await recipient("maya"))
    guard case .document(let form) = review.step else { return XCTFail("got \(review.step)") }
    for _ in 0..<100 where !form.writeGate.isShowingNotice {
      try await Task.sleep(for: .milliseconds(50))
    }

    XCTAssertTrue(form.writeGate.isShowingNotice)
    form.uploadType = .transcript
    await form.uploadDocument()
    XCTAssertEqual(documents.uploadDocumentCallCount, 0)
  }
}
