import XCTest
@testable import TheRecruitingCompass

/// What is counted about shared items, and that nothing from the item itself is.
@MainActor
final class SharedItemsUsageTests: XCTestCase {
  private var directory: URL!
  private var store: SharedItemStore!
  private var inbox: SharedItemsInbox!
  private var transport: RecordingTransport!
  private var originalTransport: (any AnalyticsTransport)!
  private var wasOptedOut = false

  nonisolated deinit {}

  override func setUp() async throws {
    originalTransport = Analytics.transport
    wasOptedOut = Analytics.isOptedOut
    transport = RecordingTransport()
    Analytics.transport = transport
    Analytics.applyConsent(optOut: false)
    directory = FileManager.default.temporaryDirectory.appending(path: "SharedItemsUsageTests-\(UUID().uuidString)")
    store = SharedItemStore(directory: directory)
    inbox = SharedItemsInbox(store: store, isShipped: true)
    inbox.userChanged(to: "user-a")
  }

  override func tearDown() async throws {
    Analytics.applyConsent(optOut: wasOptedOut)
    Analytics.transport = originalTransport
    try? FileManager.default.removeItem(at: directory)
  }

  private func share(_ kind: SharedItem.Kind) throws -> SharedItem {
    try store.add(kind: kind, title: "Secret Camp", url: URL(string: "https://secret.example.com"))
  }

  func test_eachItemIsCountedOnce_evenAfterARelaunch() throws {
    _ = try share(.event)
    inbox.reload()
    inbox.reload()
    SharedItemsInbox(store: SharedItemStore(directory: directory), isShipped: true).reload()
    XCTAssertEqual(transport.events.map(\.name), ["shared_item_received"])
    _ = try share(.video)
    inbox.reload()
    XCTAssertEqual(transport.events.compactMap { $0.properties["type"] as? String }, ["event", "video"])
  }

  func test_discardIsCounted() throws {
    let item = try share(.document)
    inbox.reload()
    inbox.discard(item)
    XCTAssertEqual(transport.events.last?.name, "shared_item_discarded")
    XCTAssertEqual(transport.events.last?.properties["type"] as? String, "document")
  }

  /// Signing out deletes items without anyone deciding against them.
  func test_signingOut_isNotCountedAsDiscarding() async throws {
    _ = try share(.event)
    inbox.reload()
    await inbox.signOut {}
    XCTAssertEqual(transport.events.map(\.name), ["shared_item_received"])
  }

  func test_savedEvent_namesTheEditedFieldsOnly() throws {
    let item = try share(.event)
    inbox.reload()
    inbox.removeSaved(item, editedFields: ["name", "start_date"])
    let saved = try XCTUnwrap(transport.events.last)
    XCTAssertEqual(saved.name, "shared_item_saved")
    XCTAssertEqual(saved.properties["edited_fields"] as? [String], ["name", "start_date"])
    for event in transport.events {
      XCTAssertTrue(Set(event.properties.keys).isSubset(of: ["type", "edited_fields", "platform"]), "\(event)")
      XCTAssertFalse("\(event.properties)".localizedCaseInsensitiveContains("secret"), "\(event)")
    }
  }

  // MARK: Edited fields

  private func form(_ change: (inout CreateEventData) -> Void = { _ in }) -> CreateEventViewModel {
    var data = CreateEventData()
    change(&data)
    return CreateEventViewModel(
      eventsService: MockEventsService(), userId: "user-a", familyUnitId: "family", draft: EventDraft(data: data))
  }

  func test_untouchedForm_hasNoEditedFields() {
    XCTAssertEqual(form().editedFields, [])
  }

  func test_everyFilledInField_isNamedWhenChanged() {
    let changes: [(String, (inout CreateEventData) -> Void)] = [
      ("type", { $0.type = .camp }), ("name", { $0.name = "Other" }), ("start_date", { $0.startDate = .distantFuture }),
      ("end_date", { $0.endDate = .distantFuture }), ("place", { $0.city = "Boise" }), ("cost", { $0.cost = "10" }),
      ("url", { $0.url = "https://example.com" })
    ]
    for (name, change) in changes {
      let form = form()
      change(&form.formData)
      XCTAssertEqual(form.editedFields, [name])
    }
  }

  func test_endDateThatFollowsTheStart_isNotCountedAsEdited() {
    let form = form { $0.startDate = nil }
    form.handleStartDateChanged(.now)
    XCTAssertNotNil(form.formData.endDate)
    XCTAssertEqual(form.editedFields, ["start_date"])
  }

  // MARK: Tip

  func test_tipIsShownOnce_andOnlyForAnEventWithALink() {
    let suite = "SharedItemsUsageTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    XCTAssertFalse(ShareTip.claim(eventLink: "  ", defaults: defaults))
    XCTAssertTrue(ShareTip.claim(eventLink: "https://example.com", defaults: defaults))
    XCTAssertFalse(ShareTip.claim(eventLink: "https://example.com", defaults: defaults))
  }
}
