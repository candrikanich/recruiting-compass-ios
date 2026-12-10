import UIKit
import XCTest
@testable import TheRecruitingCompass

@MainActor
final class ShareCardViewModelTests: XCTestCase {
  nonisolated deinit {}
  // The harness also resets the process-wide opt-out: an earlier test that identifies a user with no
  // analytics_opt_out leaves Analytics opted out (fails closed), which silently drops these events.
  private var harness: AnalyticsHarness!
  private var transport: RecordingTransport { harness.transport }

  override func setUp() {
    super.setUp()
    harness = AnalyticsHarness()
  }

  override func tearDown() {
    harness.restore()
    harness = nil
    super.tearDown()
  }

  private func makeViewModel(
    kind: ShareCardKind = .offer,
    athleteUserId: String? = "athlete-1",
    prefs: MockPreferenceManager = MockPreferenceManager(),
    logo: UIImage? = nil,
    userGraduationYear: @escaping (String) async -> Int? = { _ in nil },
    save: @escaping (UIImage) async -> ShareCardPhotoSaver.Outcome = { _ in .saved }
  ) -> ShareCardViewModel {
    ShareCardViewModel(
      kind: kind, schoolName: "University of Texas at Austin", logoUrl: nil,
      athleteName: "Jamie Rivera", athleteUserId: athleteUserId,
      preferenceService: prefs, loadLogo: { _ in logo },
      savePhoto: save, loadUserGraduationYear: userGraduationYear)
  }

  func testLoadRendersFixedSquareCardWithPlayerDetails() async {
    var details = PlayerDetails()
    details.primarySport = "Soccer"
    details.graduationYear = 2027
    let prefs = MockPreferenceManager()
    prefs.fetchPreferencesResult = .success(details)
    let viewModel = makeViewModel(prefs: prefs)

    await viewModel.load()

    XCTAssertEqual(viewModel.phase, .ready)
    XCTAssertEqual(viewModel.content.details, "Soccer · Class of 2027")
    XCTAssertEqual(viewModel.image?.size, CGSize(width: 1080, height: 1080))
    XCTAssertEqual(viewModel.image?.scale, 1)
    XCTAssertEqual(prefs.fetchPreferencesCalls.first?.userId, "athlete-1")
  }

  func testClassYearFallsBackToUsersRowWhenPlayerDetailsHaveNone() async {
    var details = PlayerDetails()
    details.primarySport = "Soccer"
    let prefs = MockPreferenceManager()
    prefs.fetchPreferencesResult = .success(details)
    var requestedIds: [String] = []
    let viewModel = makeViewModel(prefs: prefs, userGraduationYear: { id in
      requestedIds.append(id)
      return 2028
    })

    await viewModel.load()

    XCTAssertEqual(viewModel.content.details, "Soccer · Class of 2028")
    XCTAssertEqual(requestedIds, ["athlete-1"])
  }

  func testPlayerDetailsClassYearWinsOverUsersRow() async {
    var details = PlayerDetails()
    details.graduationYear = 2027
    let prefs = MockPreferenceManager()
    prefs.fetchPreferencesResult = .success(details)
    let viewModel = makeViewModel(prefs: prefs, userGraduationYear: { _ in 2030 })

    await viewModel.load()

    XCTAssertEqual(viewModel.content.details, "Class of 2027")
  }

  func testClassYearFallbackStillWorksWhenPlayerDetailsReadFails() async {
    let prefs = MockPreferenceManager()
    prefs.fetchPreferencesResult = .failure(URLError(.notConnectedToInternet))
    let viewModel = makeViewModel(prefs: prefs, userGraduationYear: { _ in 2028 })

    await viewModel.load()

    XCTAssertEqual(viewModel.content.details, "Class of 2028")
  }

  func testWithoutAthleteIdNeverReadsUsersRow() async {
    var reads = 0
    let viewModel = makeViewModel(athleteUserId: nil, userGraduationYear: { _ in reads += 1; return 2028 })

    await viewModel.load()

    XCTAssertEqual(reads, 0)
    XCTAssertEqual(viewModel.content.details, "")
  }

  func testLoadWithoutAthleteIdNeverReadsPreferences() async {
    let prefs = MockPreferenceManager()
    let viewModel = makeViewModel(athleteUserId: nil, prefs: prefs)

    await viewModel.load()

    XCTAssertTrue(prefs.fetchPreferencesCalls.isEmpty)
    XCTAssertEqual(viewModel.phase, .ready)
    XCTAssertEqual(viewModel.content.details, "")
  }

  func testFailedDetailsReadStillProducesCard() async {
    let prefs = MockPreferenceManager()
    prefs.fetchPreferencesResult = .failure(URLError(.notConnectedToInternet))
    let viewModel = makeViewModel(prefs: prefs)

    await viewModel.load()

    XCTAssertEqual(viewModel.phase, .ready)
    XCTAssertEqual(viewModel.content.details, "")
  }

  func testSaveTracksDownloadOnlyWhenSaved() async {
    let viewModel = makeViewModel()
    await viewModel.load()

    await viewModel.saveToPhotos()

    XCTAssertEqual(viewModel.saveState, .saved)
    XCTAssertEqual(transport.events.map(\.name), ["share_card_generated"])
    XCTAssertEqual(transport.events.first?.properties["kind"] as? String, "offer")
    XCTAssertEqual(transport.events.first?.properties["action"] as? String, "download")
  }

  func testDeniedAndFailedSavesTrackNothing() async {
    let denied = makeViewModel(save: { _ in .denied })
    await denied.load()
    await denied.saveToPhotos()
    XCTAssertEqual(denied.saveState, .denied)
    XCTAssertNotNil(denied.saveMessage)

    let failed = makeViewModel(save: { _ in .failed })
    await failed.load()
    await failed.saveToPhotos()
    XCTAssertEqual(failed.saveState, .failed)
    XCTAssertNotNil(failed.saveMessage)

    XCTAssertTrue(transport.events.isEmpty)
  }

  func testShareStartedTracksShareWithKind() async {
    let viewModel = makeViewModel(kind: .commitment)
    viewModel.trackShareStarted()
    XCTAssertEqual(transport.events.first?.properties["kind"] as? String, "commitment")
    XCTAssertEqual(transport.events.first?.properties["action"] as? String, "share")
  }

  func testSaveBeforeCardIsReadyDoesNothing() async {
    var saves = 0
    let viewModel = makeViewModel(save: { _ in saves += 1; return .saved })
    await viewModel.saveToPhotos()
    XCTAssertEqual(saves, 0)
    XCTAssertEqual(viewModel.saveState, .idle)
    XCTAssertTrue(transport.events.isEmpty)
  }

  func testSecondSaveWhileFirstIsInFlightIsIgnored() async {
    var saves = 0
    var release: CheckedContinuation<Void, Never>?
    let viewModel = makeViewModel(save: { _ in
      saves += 1
      if saves == 1 { await withCheckedContinuation { release = $0 } }
      return .saved
    })
    await viewModel.load()

    let first = Task { await viewModel.saveToPhotos() }
    while release == nil { await Task.yield() }
    XCTAssertEqual(viewModel.saveState, .saving)

    await viewModel.saveToPhotos()
    XCTAssertEqual(saves, 1)

    release?.resume()
    await first.value

    XCTAssertEqual(saves, 1)
    XCTAssertEqual(viewModel.saveState, .saved)
    XCTAssertEqual(transport.events.filter { $0.properties["action"] as? String == "download" }.count, 1)
  }
}
