import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ShareFormModelTests: XCTestCase {
  private var directory: URL!
  private var store: SharedItemStore!

  nonisolated deinit {}

  override func setUp() async throws {
    directory = FileManager.default.temporaryDirectory.appending(path: "ShareFormModelTests-\(UUID().uuidString)")
    store = SharedItemStore(directory: directory)
    store.setOwner("user-a")
  }

  override func tearDown() async throws {
    try? FileManager.default.removeItem(at: directory)
  }

  private func page(
    url: String = "https://register.example.com/camp?id=1", title: String = "Winter Camp"
  ) throws -> SharedContent {
    try XCTUnwrap(SharedContent(javaScriptResults: [
      "url": url, "title": title, "headings": ["Winter Prospect Camp"], "text": "Date: January 23, 2100"
    ]))
  }

  private func link(_ url: String, title: String = "") throws -> SharedContent {
    try XCTUnwrap(SharedContent(link: XCTUnwrap(URL(string: url)), title: title))
  }

  private func pdf(named name: String = "Transcript.pdf", bytes: Int64 = 3) throws -> SharedContent {
    let file = directory.appending(path: "incoming-\(UUID().uuidString)").appending(path: name)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data("pdf".utf8).write(to: file)
    let handle = try FileHandle(forWritingTo: file)
    try handle.truncate(atOffset: UInt64(bytes))
    try handle.close()
    return .pdf(file)
  }

  private func model(sharing content: SharedContent?) -> ShareFormModel {
    let model = ShareFormModel(store: store)
    model.received(content)
    return model
  }

  // MARK: What is saved

  func test_webPage_isSavedAsAnEventWithItsText() throws {
    let model = model(sharing: try page())
    XCTAssertEqual(model.stage, .ready)
    XCTAssertEqual(model.kind, .event)
    XCTAssertEqual(model.title, "Winter Camp")

    XCTAssertTrue(model.save())

    let item = try XCTUnwrap(store.items().first)
    XCTAssertEqual(item.kind, .event)
    XCTAssertEqual(item.ownerId, "user-a")
    XCTAssertEqual(item.url?.absoluteString, "https://register.example.com/camp?id=1")
    XCTAssertEqual(try store.page(for: item)?.text, "Date: January 23, 2100")
  }

  /// The review form prefers a name typed here over the page's heading, so an untouched title must not look typed.
  func test_untouchedTitle_leavesTheNameToThePageHeading() throws {
    XCTAssertTrue(model(sharing: try page()).save())
    XCTAssertEqual(try reviewedName(), "Winter Prospect Camp")
  }

  func test_editedTitle_becomesTheEventName() throws {
    let model = model(sharing: try page())
    model.title = "  Boise camp  "
    XCTAssertTrue(model.save())
    XCTAssertEqual(store.items().first?.title, "Boise camp")
    XCTAssertEqual(try reviewedName(), "Boise camp")
  }

  func test_clearedTitle_fallsBackToThePagesOwn() throws {
    let model = model(sharing: try page())
    model.title = "   "
    XCTAssertTrue(model.save())
    XCTAssertEqual(store.items().first?.title, "Winter Camp")
  }

  func test_linkWithoutATitle_isListedByItsSiteButNeverNamedAfterIt() throws {
    let model = model(sharing: try link("https://camps.example.com/9"))
    XCTAssertEqual(model.title, "camps.example.com")
    XCTAssertTrue(model.save())
    XCTAssertEqual(try reviewedName(), "", "A web address isn't an event name")
  }

  func test_videoSites_areSavedAsVideosWithoutThePageText() throws {
    for site in ["https://www.hudl.com/video/3/1/2", "https://youtu.be/abc", "https://m.youtube.com/watch?v=1", "https://vimeo.com/1"] {
      let model = model(sharing: try page(url: site))
      XCTAssertEqual(model.kind, .video, site)
      XCTAssertTrue(model.save())
      let item = try XCTUnwrap(store.items().first)
      XCTAssertEqual(item.kind, .video, site)
      XCTAssertNil(try store.page(for: item), "Only the event form reads the page")
      try store.remove(item)
    }
  }

  func test_typeCanBeChangedForALink() throws {
    let model = model(sharing: try page())
    XCTAssertEqual(model.kinds, [.event, .video])
    model.kind = .video
    XCTAssertTrue(model.save())
    XCTAssertEqual(store.items().first?.kind, .video)
  }

  func test_pdf_isSavedAsADocumentWithItsFile() throws {
    let model = model(sharing: try pdf(named: "Fall Transcript.pdf"))
    XCTAssertEqual(model.kinds, [.document])
    XCTAssertEqual(model.title, "Fall Transcript")
    XCTAssertTrue(model.save())
    let item = try XCTUnwrap(store.items().first)
    XCTAssertEqual(item.kind, .document)
    XCTAssertEqual(item.fileName, "Fall Transcript.pdf")
    XCTAssertEqual(try String(contentsOf: XCTUnwrap(store.fileURL(for: item)), encoding: .utf8), "pdf")
  }

  private func reviewedName() throws -> String {
    let item = try XCTUnwrap(store.items().first)
    return SharedPageParser.draft(
      page: try store.page(for: item), title: item.title, url: item.url, sharedAt: item.createdAt).data.name
  }

  // MARK: What is refused

  func test_signedOut_savesNothingAndSaysSo() throws {
    store.setOwner(nil)
    XCTAssertEqual(model(sharing: try page()).stage, .blocked(.signedOut))
  }

  /// Signing out in the app while the sheet is open, as in Split View.
  func test_signedOutWhileTheSheetIsOpen_savesNothing() throws {
    let model = model(sharing: try page())
    store.setOwner(nil)
    XCTAssertFalse(model.save())
    XCTAssertEqual(model.stage, .blocked(.signedOut))
    store.setOwner("user-a")
    XCTAssertEqual(store.items(), [])
  }

  func test_switchedOff_isRefusedUntilSwitchedBackOn() throws {
    store.setAcceptsItems(false)
    XCTAssertEqual(model(sharing: try page()).stage, .blocked(.switchedOff))
    store.setAcceptsItems(true)
    XCTAssertEqual(model(sharing: try page()).stage, .ready)
  }

  func test_nothingUsable_isRefused() {
    XCTAssertEqual(model(sharing: nil).stage, .blocked(.unreadable))
  }

  /// Saved as a page, it would become an event named after the website.
  func test_pdfOpenInSafari_isRefusedWithTheWayAround() throws {
    let content = try XCTUnwrap(SharedContent(javaScriptResults: [
      "url": "https://example.com/transcript.pdf", "title": "", "isPDF": true, "headings": [String](), "text": ""
    ]))
    let model = model(sharing: content)
    XCTAssertEqual(model.stage, .blocked(.pdfInSafari))
    XCTAssertFalse(model.save())
    XCTAssertEqual(store.items(), [])
  }

  func test_pdfTooLargeToUpload_isRefusedHereNotAtReview() throws {
    XCTAssertEqual(model(sharing: try pdf(bytes: 100 * 1024 * 1024)).stage, .ready)
    XCTAssertEqual(model(sharing: try pdf(bytes: 100 * 1024 * 1024 + 1)).stage, .blocked(.tooLarge))
  }

  func test_noSharedFolder_reportsTheFailure() throws {
    // A file where the items folder should be, so nothing can be written.
    try Data().write(to: directory.appending(path: "SharedItems"))
    let model = model(sharing: try page())
    XCTAssertFalse(model.save())
    XCTAssertEqual(model.errorText, "That didn't save. Check that your device has free space, then try again.")
    XCTAssertEqual(model.stage, .ready, "The user can try again")
  }

  // MARK: Reading what was shared

  func test_onlyWebAddressesAreAccepted() throws {
    XCTAssertNil(SharedContent(link: try XCTUnwrap(URL(string: "file:///private/photo.jpg")), title: "Photo"))
    XCTAssertNil(SharedContent(link: try XCTUnwrap(URL(string: "mailto:coach@example.com")), title: "Coach"))
    XCTAssertNil(SharedContent(javaScriptResults: ["url": "about:blank", "title": "Blank"]))
    XCTAssertNil(SharedContent(javaScriptResults: ["title": "No address"]))
  }

  func test_titleSpreadOverLines_becomesOneLine() throws {
    XCTAssertEqual(model(sharing: try link("https://example.com", title: " Winter\n  Camp ")).title, "Winter Camp")
  }
}
