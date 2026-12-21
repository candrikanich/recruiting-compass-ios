import XCTest
@testable import TheRecruitingCompass

@MainActor
final class AboutTestCrashTests: XCTestCase {
  nonisolated deinit {}

  private var crashCount = 0

  private func makeSUT(isTestFlight: Bool) -> AboutViewModel {
    crashCount = 0
    return AboutViewModel(
      feedbackService: MockFeedbackService(),
      isTestFlight: { isTestFlight },
      crash: { [unowned self] in self.crashCount += 1 }
    )
  }

  private func tapVersion(_ sut: AboutViewModel, times: Int) async {
    for _ in 0..<times { await sut.registerVersionTap() }
  }

  func test_testFlight_sevenTapsOfferTheTestCrash() async {
    let sut = makeSUT(isTestFlight: true)
    await tapVersion(sut, times: AboutViewModel.versionTapsToRevealTestCrash)
    XCTAssertTrue(sut.isTestCrashOffered)
  }

  func test_tapsToRevealIsSeven() {
    XCTAssertEqual(AboutViewModel.versionTapsToRevealTestCrash, 7)
  }

  func test_testFlight_literalSixTapsDoNotOfferAndSevenDo() async {
    let sut = makeSUT(isTestFlight: true)
    await tapVersion(sut, times: 6)
    XCTAssertFalse(sut.isTestCrashOffered)
    await tapVersion(sut, times: 1)
    XCTAssertTrue(sut.isTestCrashOffered)
  }

  func test_requestAsksForConfirmationWithoutCrashing() async {
    let sut = makeSUT(isTestFlight: true)
    await tapVersion(sut, times: 7)
    sut.requestTestCrash()
    XCTAssertTrue(sut.isTestCrashConfirmationShown)
    XCTAssertEqual(crashCount, 0)
  }

  func test_requestBeforeRevealShowsNothing() {
    let sut = makeSUT(isTestFlight: true)
    sut.requestTestCrash()
    XCTAssertFalse(sut.isTestCrashConfirmationShown)
  }

  func test_testFlight_sixTapsDoNotOfferIt() async {
    let sut = makeSUT(isTestFlight: true)
    await tapVersion(sut, times: AboutViewModel.versionTapsToRevealTestCrash - 1)
    XCTAssertFalse(sut.isTestCrashOffered)
  }

  func test_notTestFlight_neverOffersTheTestCrash() async {
    let sut = makeSUT(isTestFlight: false)
    await tapVersion(sut, times: AboutViewModel.versionTapsToRevealTestCrash * 3)
    XCTAssertFalse(sut.isTestCrashOffered)
  }

  func test_notTestFlight_confirmDoesNotCrash() async {
    let sut = makeSUT(isTestFlight: false)
    await tapVersion(sut, times: AboutViewModel.versionTapsToRevealTestCrash)
    sut.confirmTestCrash()
    XCTAssertEqual(crashCount, 0)
  }

  func test_confirmBeforeRevealDoesNotCrash() {
    let sut = makeSUT(isTestFlight: true)
    sut.confirmTestCrash()
    XCTAssertEqual(crashCount, 0)
  }

  func test_testFlight_confirmAfterRevealCrashesOnce() async {
    let sut = makeSUT(isTestFlight: true)
    await tapVersion(sut, times: AboutViewModel.versionTapsToRevealTestCrash)
    sut.confirmTestCrash()
    XCTAssertEqual(crashCount, 1)
  }
}
